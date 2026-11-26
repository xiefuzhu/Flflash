import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../contracts/repositories_and_services.dart';
import '../models/csv_models.dart';

/// Method channel name used to pull cold-start / buffered incoming CSV intents.
const String kIncomingCsvMethodChannel = 'com.mc00.flash/incoming_csv';

/// Method name invoked on [kIncomingCsvMethodChannel] to consume pending CSV.
const String kConsumeInitialCsvMethod = 'consumeInitialCsv';

/// Event channel name used to stream warm-resume (`onNewIntent`) CSV payloads.
const String kIncomingCsvEventChannel = 'com.mc00.flash/incoming_csv_stream';

typedef IncomingCsvBytesReader = Future<Uint8List?> Function(String path);

/// Android `MethodChannel` + `EventChannel` implementation of
/// [IncomingCsvSource].
///
/// Non-Android platforms safely short-circuit to `null` / `Stream.empty()`
/// unless [isAndroidOverride] is set to `true` (used in host unit tests).
class MethodChannelIncomingCsvSource implements IncomingCsvSource {
  MethodChannelIncomingCsvSource({
    MethodChannel? methodChannel,
    EventChannel? eventChannel,
    BinaryMessenger? binaryMessenger,
    this.isAndroidOverride,
    IncomingCsvBytesReader? readFileBytes,
  }) : _methodChannel =
           methodChannel ??
           MethodChannel(
             kIncomingCsvMethodChannel,
             const StandardMethodCodec(),
             binaryMessenger,
           ),
       _eventChannel =
           eventChannel ??
           EventChannel(
             kIncomingCsvEventChannel,
             const StandardMethodCodec(),
             binaryMessenger,
           ),
       _readFileBytes = readFileBytes ?? _defaultReadIncomingFileBytes;

  final MethodChannel _methodChannel;
  final EventChannel _eventChannel;
  final bool? isAndroidOverride;
  final IncomingCsvBytesReader _readFileBytes;

  bool get _isAndroid => isAndroidOverride ?? (!kIsWeb && Platform.isAndroid);

  static Future<Uint8List?> _defaultReadIncomingFileBytes(String path) async {
    try {
      final file = File(path);
      if (!await file.exists()) {
        return null;
      }
      return await file.readAsBytes();
    } on Object {
      return null;
    }
  }

  Future<IncomingCsvPayload?> _decodePayload(Object? raw) async {
    if (raw is! Map<Object?, Object?>) {
      return null;
    }

    final rawPath = raw['path'];
    if (rawPath is! String) {
      return null;
    }
    final trimmedPath = rawPath.trim();
    if (trimmedPath.isEmpty) {
      return null;
    }

    final rawDisplayName = raw['displayName'];
    final displayName =
        (rawDisplayName is String && rawDisplayName.trim().isNotEmpty)
        ? rawDisplayName.trim()
        : p.basename(trimmedPath);

    Uint8List? bytes;
    final inlineBytes = raw['bytes'];
    if (inlineBytes is Uint8List) {
      bytes = inlineBytes;
    } else {
      try {
        bytes = await _readFileBytes(trimmedPath);
      } on Object {
        bytes = null;
      }
    }

    return IncomingCsvPayload(
      path: trimmedPath,
      displayName: displayName,
      bytes: bytes,
    );
  }

  @override
  Future<IncomingCsvPayload?> consumeInitialCsv() async {
    if (!_isAndroid) {
      return null;
    }
    try {
      final raw = await _methodChannel.invokeMethod<Object?>(
        kConsumeInitialCsvMethod,
      );
      return await _decodePayload(raw);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  @override
  Stream<IncomingCsvPayload> watchIncomingCsv() {
    if (!_isAndroid) {
      return const Stream<IncomingCsvPayload>.empty();
    }

    final channelName = _eventChannel.name;
    final codec = _eventChannel.codec;
    final messenger = _eventChannel.binaryMessenger;
    final lifecycleChannel = MethodChannel(channelName, codec, messenger);

    late final StreamController<IncomingCsvPayload> controller;
    var pendingQueue = Future<void>.value();

    controller = StreamController<IncomingCsvPayload>.broadcast(
      onListen: () async {
        messenger.setMessageHandler(channelName, (ByteData? reply) {
          final done = Completer<ByteData?>();
          pendingQueue = pendingQueue.then((_) async {
            try {
              if (reply == null) {
                if (!controller.isClosed) {
                  await controller.close();
                }
              } else {
                try {
                  final Object? decoded = codec.decodeEnvelope(reply);
                  final payload = await _decodePayload(decoded);
                  if (payload != null && !controller.isClosed) {
                    controller.add(payload);
                  }
                } on PlatformException {
                  // Ignore rejected event envelopes from native bridge.
                }
              }
            } finally {
              done.complete(null);
            }
          });
          return done.future;
        });

        try {
          await lifecycleChannel.invokeMethod<void>('listen');
        } on MissingPluginException {
          messenger.setMessageHandler(channelName, null);
          if (!controller.isClosed) {
            await controller.close();
          }
        } on PlatformException {
          // Degrade gracefully when native stream activation reports an error.
        }
      },
      onCancel: () async {
        messenger.setMessageHandler(channelName, null);
        try {
          await lifecycleChannel.invokeMethod<void>('cancel');
        } on MissingPluginException {
          // Plugin absent in headless or host test environment; ignore safely.
        } on PlatformException {
          // Ignore stream deactivation error safely.
        }
      },
    );

    return controller.stream;
  }
}
