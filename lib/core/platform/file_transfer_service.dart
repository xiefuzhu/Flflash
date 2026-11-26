import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../contracts/repositories_and_services.dart';
import '../models/csv_models.dart';

/// Lightweight representation of a picked file returned by an injectable
/// picker adapter before fallback path reading is applied.
@immutable
class RawPickedFile {
  const RawPickedFile({
    required this.name,
    this.bytes,
    this.path,
  });

  final String name;
  final Uint8List? bytes;
  final String? path;
}

typedef PickRawCsvFileCallback = Future<RawPickedFile?> Function();

typedef SaveRawCsvFileCallback = Future<Uri?> Function({
  required String fileName,
  required Uint8List bytes,
  required String mimeType,
});

typedef ShareCsvFilesCallback = Future<ShareResult> Function(
  ShareParams params,
);

typedef TempDirectoryProvider = Future<Directory> Function();

typedef ReadFileBytesCallback = Future<Uint8List> Function(String path);

typedef WriteFileBytesCallback = Future<void> Function(
  String path,
  Uint8List bytes,
);

final RegExp _illegalFileNameChars = RegExp(r'[<>:"/\\|?*\x00-\x1F]');
final RegExp _windowsReservedStem = RegExp(
  r'^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])$',
  caseSensitive: false,
);

/// Cleans illegal path characters, strips trailing dots/spaces, avoids Windows
/// reserved device names, and guarantees a `.csv` extension.
String sanitizeCsvFileName(
  String rawFileName, {
  String fallbackStem = 'mc00Flash_export',
}) {
  var candidate = rawFileName.trim().replaceAll(_illegalFileNameChars, '_');

  if (candidate.toLowerCase().endsWith('.csv')) {
    candidate = candidate.substring(0, candidate.length - 4);
  }

  // Strip leading/trailing whitespace and trailing dots forbidden on Windows.
  candidate = candidate.trim().replaceAll(RegExp(r'[.\s]+$'), '');

  if (candidate.isEmpty || RegExp(r'^_+$').hasMatch(candidate)) {
    candidate = fallbackStem;
  } else if (_windowsReservedStem.hasMatch(candidate)) {
    candidate = '_$candidate';
  }

  return '$candidate.csv';
}

/// Default production implementation of [FileTransferService] across Android,
/// Windows, and macOS with desktop share-to-save fallback.
class DefaultFileTransferService implements FileTransferService {
  DefaultFileTransferService({
    PickRawCsvFileCallback? pickFile,
    SaveRawCsvFileCallback? saveFile,
    ShareCsvFilesCallback? shareFiles,
    TempDirectoryProvider? getTempDirectory,
    ReadFileBytesCallback? readFileBytes,
    WriteFileBytesCallback? writeFileBytes,
  }) : _pickFile = pickFile ?? _defaultPickFile,
       _saveFile = saveFile ?? _defaultSaveFile,
       _shareFiles = shareFiles ?? _defaultShareFiles,
       _getTempDirectory = getTempDirectory ?? getTemporaryDirectory,
       _readFileBytes = readFileBytes ?? _defaultReadFileBytes,
       _writeFileBytes = writeFileBytes ?? _defaultWriteFileBytes;

  final PickRawCsvFileCallback _pickFile;
  final SaveRawCsvFileCallback _saveFile;
  final ShareCsvFilesCallback _shareFiles;
  final TempDirectoryProvider _getTempDirectory;
  final ReadFileBytesCallback _readFileBytes;
  final WriteFileBytesCallback _writeFileBytes;

  static Future<RawPickedFile?> _defaultPickFile() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const <String>['csv', 'txt'],
    );
    if (files.isEmpty) {
      return null;
    }
    final picked = files.first;
    Uint8List? bytes;
    try {
      bytes = await picked.readAsBytes();
    } on Object {
      bytes = null;
    }
    return RawPickedFile(
      name: picked.name,
      bytes: bytes,
      path: picked.path,
    );
  }

  static Future<Uri?> _defaultSaveFile({
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
  }) {
    return FilePicker.saveFile(
      fileName: fileName,
      bytes: bytes,
      mimeType: mimeType,
    );
  }

  static Future<ShareResult> _defaultShareFiles(ShareParams params) {
    return SharePlus.instance.share(params);
  }

  static Future<Uint8List> _defaultReadFileBytes(String path) {
    return File(path).readAsBytes();
  }

  static Future<void> _defaultWriteFileBytes(
    String path,
    Uint8List bytes,
  ) async {
    final file = File(path);
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes, flush: true);
  }

  @override
  Future<PickedCsvFile?> pickCsvFile() async {
    final raw = await _pickFile();
    if (raw == null) {
      return null;
    }

    final rawBytes = raw.bytes;
    final rawPath = raw.path;
    late final Uint8List resolvedBytes;

    if (rawBytes != null && rawBytes.isNotEmpty) {
      resolvedBytes = rawBytes;
    } else if (rawPath != null && rawPath.isNotEmpty) {
      resolvedBytes = await _readFileBytes(rawPath);
    } else if (rawBytes != null) {
      resolvedBytes = rawBytes;
    } else {
      throw FileSystemException(
        'Selected CSV file provides neither byte data nor a readable path.',
        raw.name,
      );
    }

    final trimmedName = raw.name.trim();
    final resolvedName = trimmedName.isNotEmpty
        ? trimmedName
        : (rawPath != null && rawPath.isNotEmpty
              ? p.basename(rawPath)
              : 'import.csv');

    return PickedCsvFile(
      fileName: resolvedName,
      bytes: resolvedBytes,
      path: rawPath,
    );
  }

  @override
  Future<String?> saveCsvFile({
    required String suggestedFileName,
    required Uint8List bytes,
  }) async {
    final safeFileName = sanitizeCsvFileName(suggestedFileName);
    final savedUri = await _saveFile(
      fileName: safeFileName,
      bytes: bytes,
      mimeType: 'text/csv',
    );
    if (savedUri == null) {
      return null;
    }

    if (savedUri.scheme == 'file' || savedUri.scheme.isEmpty) {
      final outputPath = savedUri.scheme == 'file'
          ? savedUri.toFilePath()
          : savedUri.path;
      if (outputPath.isEmpty) {
        return null;
      }
      final outputFile = File(outputPath);
      final exists = await outputFile.exists();
      final needsWrite =
          !exists || (bytes.isNotEmpty && await outputFile.length() == 0);
      if (needsWrite) {
        await _writeFileBytes(outputPath, bytes);
      }
      return outputPath;
    }

    return savedUri.toString();
  }

  @override
  Future<ShareTransferOutcome> shareCsvFile({
    required String fileName,
    required Uint8List bytes,
  }) async {
    final safeFileName = sanitizeCsvFileName(fileName);
    try {
      final tempRoot = await _getTempDirectory();
      final tempFilePath = p.join(tempRoot.path, 'share', safeFileName);
      await _writeFileBytes(tempFilePath, bytes);

      final shareResult = await _shareFiles(
        ShareParams(
          files: <XFile>[
            XFile(
              tempFilePath,
              name: safeFileName,
              mimeType: 'text/csv',
            ),
          ],
        ),
      );

      return switch (shareResult.status) {
        ShareResultStatus.dismissed => const ShareTransferOutcome(
          kind: ShareOutcomeKind.cancelled,
        ),
        ShareResultStatus.success || ShareResultStatus.unavailable =>
          const ShareTransferOutcome(kind: ShareOutcomeKind.shared),
      };
    } on Object {
      final savedPath = await saveCsvFile(
        suggestedFileName: safeFileName,
        bytes: bytes,
      );
      if (savedPath == null) {
        return const ShareTransferOutcome(kind: ShareOutcomeKind.cancelled);
      }
      return ShareTransferOutcome(
        kind: ShareOutcomeKind.savedFallback,
        savedPath: savedPath,
      );
    }
  }
}
