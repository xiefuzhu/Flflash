import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mc00_flash/core/models/csv_models.dart';
import 'package:mc00_flash/core/platform/platform.dart';
import 'package:path/path.dart' as p;
import 'package:share_plus/share_plus.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const methodChannel = MethodChannel(kIncomingCsvMethodChannel);
  const eventChannel = EventChannel(kIncomingCsvEventChannel);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() {
    messenger.setMockMethodCallHandler(methodChannel, null);
    messenger.setMockStreamHandler(eventChannel, null);
  });

  group('MethodChannelIncomingCsvSource', () {
    test(
      'pulls cold-start CSV payload via consumeInitialCsv and loads bytes',
      () async {
        final methodCalls = <MethodCall>[];
        final expectedBytes = Uint8List.fromList(
          utf8.encode('\uFEFFcard_id,front,back\r\n1,Q,0012\r\n'),
        );

        messenger.setMockMethodCallHandler(methodChannel, (call) async {
          methodCalls.add(call);
          if (call.method == kConsumeInitialCsvMethod) {
            return <String, Object?>{
              'path': '/data/user/0/com.mc00.flash/cache/incoming/deck.csv',
              'displayName': '四级词汇.csv',
            };
          }
          return null;
        });

        final source = MethodChannelIncomingCsvSource(
          isAndroidOverride: true,
          readFileBytes: (path) async {
            expect(
              path,
              '/data/user/0/com.mc00.flash/cache/incoming/deck.csv',
            );
            return expectedBytes;
          },
        );

        final payload = await source.consumeInitialCsv();

        expect(methodCalls, hasLength(1));
        expect(methodCalls.single.method, 'consumeInitialCsv');
        expect(payload, isNotNull);
        expect(
          payload!.path,
          '/data/user/0/com.mc00.flash/cache/incoming/deck.csv',
        );
        expect(payload.displayName, '四级词汇.csv');
        expect(payload.bytes, orderedEquals(expectedBytes));
      },
    );

    test(
      'returns null on consumeInitialCsv when native bridge has no pending intent',
      () async {
        var callCount = 0;
        messenger.setMockMethodCallHandler(methodChannel, (call) async {
          callCount++;
          return null;
        });

        final source = MethodChannelIncomingCsvSource(isAndroidOverride: true);
        final payload = await source.consumeInitialCsv();

        expect(callCount, 1);
        expect(payload, isNull);
      },
    );

    test(
      'receives warm-resume CSV events from EventChannel in FIFO order',
      () async {
        MockStreamHandlerEventSink? activeSink;
        var cancelCalled = false;

        messenger.setMockStreamHandler(
          eventChannel,
          MockStreamHandler.inline(
            onListen: (arguments, events) {
              activeSink = events;
              events.success(<String, Object?>{
                'path': '/data/user/0/com.mc00.flash/cache/incoming/a.csv',
                'displayName': 'first.csv',
              });
            },
            onCancel: (arguments) {
              cancelCalled = true;
              activeSink = null;
            },
          ),
        );

        final fileContents = <String, Uint8List>{
          '/data/user/0/com.mc00.flash/cache/incoming/a.csv':
              Uint8List.fromList(utf8.encode('front,back\r\nA,0001\r\n')),
          '/data/user/0/com.mc00.flash/cache/incoming/b.csv':
              Uint8List.fromList(utf8.encode('front,back\r\nB,0002\r\n')),
        };

        final source = MethodChannelIncomingCsvSource(
          isAndroidOverride: true,
          readFileBytes: (path) async => fileContents[path],
        );

        final received = <IncomingCsvPayload>[];
        final twoEventsReady = Completer<void>();

        final subscription = source.watchIncomingCsv().listen((event) {
          received.add(event);
          if (received.length == 2 && !twoEventsReady.isCompleted) {
            twoEventsReady.complete();
          }
        });

        // Push a malformed payload (ignored) followed by a valid second event.
        await Future<void>.delayed(Duration.zero);
        activeSink!.success(<String, Object?>{'path': '   '});
        activeSink!.success(<String, Object?>{
          'path': '/data/user/0/com.mc00.flash/cache/incoming/b.csv',
          'displayName': '',
        });

        await twoEventsReady.future.timeout(const Duration(seconds: 2));
        await subscription.cancel();

        expect(received, hasLength(2));
        expect(received[0].displayName, 'first.csv');
        expect(
          utf8.decode(received[0].bytes!),
          'front,back\r\nA,0001\r\n',
        );
        expect(received[1].displayName, 'b.csv');
        expect(
          utf8.decode(received[1].bytes!),
          'front,back\r\nB,0002\r\n',
        );
        expect(cancelCalled, isTrue);
      },
    );

    test(
      'short-circuits to null and empty stream on non-Android platforms',
      () async {
        var methodInvoked = false;
        var streamSubscribed = false;

        messenger.setMockMethodCallHandler(methodChannel, (call) async {
          methodInvoked = true;
          return <String, Object?>{
            'path': '/tmp/should_not_read.csv',
            'displayName': 'should_not_read.csv',
          };
        });
        messenger.setMockStreamHandler(
          eventChannel,
          MockStreamHandler.inline(
            onListen: (arguments, events) {
              streamSubscribed = true;
            },
          ),
        );

        final source = MethodChannelIncomingCsvSource(isAndroidOverride: false);

        final initial = await source.consumeInitialCsv();
        final streamItems = await source.watchIncomingCsv().toList();

        expect(initial, isNull);
        expect(streamItems, isEmpty);
        expect(methodInvoked, isFalse);
        expect(streamSubscribed, isFalse);
      },
    );

    test(
      'tolerates MissingPluginException on both MethodChannel and EventChannel',
      () async {
        // Intentionally leave mock handlers unregistered so binaryMessenger
        // throws MissingPluginException on invokeMethod('consumeInitialCsv')
        // and invokeMethod('listen').
        final source = MethodChannelIncomingCsvSource(isAndroidOverride: true);

        final initial = await source.consumeInitialCsv();
        final streamItems = await source
            .watchIncomingCsv()
            .toList()
            .timeout(const Duration(seconds: 2));

        expect(initial, isNull);
        expect(streamItems, isEmpty);
      },
    );
  });

  group('DefaultFileTransferService and sanitizeCsvFileName', () {
    late Directory sandboxDir;
    final createdFiles = <File>[];
    final createdSubdirs = <Directory>[];

    setUp(() async {
      sandboxDir = await Directory.systemTemp.createTemp('mc00_wp7_test_');
    });

    tearDown(() async {
      for (final file in createdFiles.reversed) {
        if (await file.exists()) {
          await file.delete();
        }
      }
      createdFiles.clear();
      for (final dir in createdSubdirs.reversed) {
        if (await dir.exists()) {
          await dir.delete();
        }
      }
      createdSubdirs.clear();
      if (await sandboxDir.exists()) {
        await sandboxDir.delete();
      }
    });

    test('sanitizes illegal characters, reserved names, and .csv suffix', () {
      expect(sanitizeCsvFileName('  英语:四级/高频?.csv  '), '英语_四级_高频_.csv');
      expect(sanitizeCsvFileName('deck_export'), 'deck_export.csv');
      expect(sanitizeCsvFileName('CON.csv'), '_CON.csv');
      expect(sanitizeCsvFileName('   ...   '), 'mc00Flash_export.csv');
    });

    test(
      'pickCsvFile falls back to File(path).readAsBytes when picker bytes are null',
      () async {
        final csvPath = p.join(sandboxDir.path, 'disk_fallback.csv');
        final expectedBytes = Uint8List.fromList(
          <int>[0xEF, 0xBB, 0xBF, ...utf8.encode('front,back\r\nQ,0012\r\n')],
        );
        final diskFile = File(csvPath);
        await diskFile.writeAsBytes(expectedBytes, flush: true);
        createdFiles.add(diskFile);

        final service = DefaultFileTransferService(
          pickFile: () async => RawPickedFile(
            name: 'disk_fallback.csv',
            bytes: null,
            path: csvPath,
          ),
        );

        final picked = await service.pickCsvFile();

        expect(picked, isNotNull);
        expect(picked!.fileName, 'disk_fallback.csv');
        expect(picked.path, csvPath);
        expect(picked.bytes, orderedEquals(expectedBytes));
      },
    );

    test('pickCsvFile returns null when user cancels picker', () async {
      final service = DefaultFileTransferService(pickFile: () async => null);
      expect(await service.pickCsvFile(), isNull);
    });

    test(
      'saveCsvFile ensures disk write when desktop dialog returns path without writing',
      () async {
        final targetPath = p.join(sandboxDir.path, 'exported_cards.csv');
        createdFiles.add(File(targetPath));

        final payloadBytes = Uint8List.fromList(
          <int>[0xEF, 0xBB, 0xBF, ...utf8.encode('card_id,front\r\n1,0012\r\n')],
        );

        String? capturedName;
        String? capturedMime;

        final service = DefaultFileTransferService(
          saveFile: ({
            required fileName,
            required bytes,
            required mimeType,
          }) async {
            capturedName = fileName;
            capturedMime = mimeType;
            // Simulate a desktop dialog returning only the destination URI
            // without writing bytes itself.
            return Uri.file(targetPath);
          },
        );

        final savedPath = await service.saveCsvFile(
          suggestedFileName: 'exported:cards',
          bytes: payloadBytes,
        );

        expect(capturedName, 'exported_cards.csv');
        expect(capturedMime, 'text/csv');
        expect(savedPath, targetPath);
        expect(await File(targetPath).exists(), isTrue);
        expect(await File(targetPath).readAsBytes(), orderedEquals(payloadBytes));
      },
    );

    test(
      'shareCsvFile writes temp share file and returns shared on native success',
      () async {
        final shareSubdir = Directory(p.join(sandboxDir.path, 'share'));
        final expectedTempFile = File(p.join(shareSubdir.path, '词汇组.csv'));
        createdFiles.add(expectedTempFile);
        createdSubdirs.add(shareSubdir);

        final payloadBytes = Uint8List.fromList(
          utf8.encode('\uFEFFfront,back\r\nhello,world\r\n'),
        );
        ShareParams? capturedParams;

        final service = DefaultFileTransferService(
          getTempDirectory: () async => sandboxDir,
          shareFiles: (params) async {
            capturedParams = params;
            return const ShareResult('shared_action', ShareResultStatus.success);
          },
        );

        final outcome = await service.shareCsvFile(
          fileName: '词汇组',
          bytes: payloadBytes,
        );

        expect(outcome.kind, ShareOutcomeKind.shared);
        expect(outcome.savedPath, isNull);
        expect(capturedParams, isNotNull);
        expect(capturedParams!.files, hasLength(1));
        expect(capturedParams!.files!.single.mimeType, 'text/csv');
        expect(capturedParams!.files!.single.path, expectedTempFile.path);
        expect(
          await expectedTempFile.readAsBytes(),
          orderedEquals(payloadBytes),
        );
      },
    );

    test(
      'shareCsvFile falls back to saveCsvFile and returns savedFallback on desktop share error',
      () async {
        final shareSubdir = Directory(p.join(sandboxDir.path, 'share'));
        final expectedTempFile = File(p.join(shareSubdir.path, 'fallback_deck.csv'));
        final fallbackSavePath = p.join(sandboxDir.path, 'saved_fallback.csv');
        createdFiles
          ..add(expectedTempFile)
          ..add(File(fallbackSavePath));
        createdSubdirs.add(shareSubdir);

        final payloadBytes = Uint8List.fromList(
          <int>[0xEF, 0xBB, 0xBF, ...utf8.encode('front,back\r\nA,0012\r\n')],
        );

        final service = DefaultFileTransferService(
          getTempDirectory: () async => sandboxDir,
          shareFiles: (params) async {
            throw UnimplementedError('Desktop file sharing unavailable');
          },
          saveFile: ({
            required fileName,
            required bytes,
            required mimeType,
          }) async {
            expect(fileName, 'fallback_deck.csv');
            return Uri.file(fallbackSavePath);
          },
        );

        final outcome = await service.shareCsvFile(
          fileName: 'fallback/deck.csv',
          bytes: payloadBytes,
        );

        expect(outcome.kind, ShareOutcomeKind.savedFallback);
        expect(outcome.savedPath, fallbackSavePath);
        expect(
          await File(fallbackSavePath).readAsBytes(),
          orderedEquals(payloadBytes),
        );
      },
    );

    test(
      'shareCsvFile returns cancelled when desktop share fails and user cancels save-as dialog',
      () async {
        final shareSubdir = Directory(p.join(sandboxDir.path, 'share'));
        final expectedTempFile = File(p.join(shareSubdir.path, 'cancel_deck.csv'));
        createdFiles.add(expectedTempFile);
        createdSubdirs.add(shareSubdir);

        final service = DefaultFileTransferService(
          getTempDirectory: () async => sandboxDir,
          shareFiles: (params) async {
            throw PlatformException(
              code: 'SHARE_FAILED',
              message: 'Native share sheet failed on desktop',
            );
          },
          saveFile: ({
            required fileName,
            required bytes,
            required mimeType,
          }) async => null,
        );

        final outcome = await service.shareCsvFile(
          fileName: 'cancel_deck.csv',
          bytes: Uint8List.fromList(<int>[1, 2, 3]),
        );

        expect(outcome.kind, ShareOutcomeKind.cancelled);
        expect(outcome.savedPath, isNull);
      },
    );
  });
}
