import 'dart:convert';
import 'dart:typed_data';

import 'package:fast_gbk/fast_gbk.dart';

import '../../core/contracts/repositories_and_services.dart';
import '../../core/models/csv_models.dart';

enum _FieldParseState {
  recordStart,
  fieldStart,
  inUnquotedField,
  inQuotedField,
  afterClosingQuote,
}

/// Strict RFC 4180 CSV encoder and decoder with zero implicit type coercion.
class Rfc4180CsvCodec implements CsvCodec {
  const Rfc4180CsvCodec();

  static const List<int> _utf8Bom = <int>[0xEF, 0xBB, 0xBF];
  static const Utf8Decoder _strictUtf8Decoder = Utf8Decoder(
    allowMalformed: false,
  );
  static const GbkCodec _strictGbkCodec = GbkCodec(allowMalformed: false);

  @override
  Uint8List encodeCsvRows(
    List<List<String>> rows, {
    bool includeUtf8Bom = true,
  }) {
    final buffer = StringBuffer();
    for (final row in rows) {
      if (row.length == 1 && row[0].isEmpty) {
        buffer.write('""\r\n');
        continue;
      }
      for (var i = 0; i < row.length; i++) {
        if (i > 0) {
          buffer.write(',');
        }
        buffer.write(_encodeCell(row[i]));
      }
      buffer.write('\r\n');
    }

    final bodyBytes = utf8.encode(buffer.toString());
    if (!includeUtf8Bom) {
      return Uint8List.fromList(bodyBytes);
    }
    final out = Uint8List(_utf8Bom.length + bodyBytes.length);
    out.setRange(0, _utf8Bom.length, _utf8Bom);
    out.setRange(_utf8Bom.length, out.length, bodyBytes);
    return out;
  }

  String _encodeCell(String cell) {
    if (!_needsQuoting(cell)) {
      return cell;
    }
    final escaped = cell.replaceAll('"', '""');
    return '"$escaped"';
  }

  bool _needsQuoting(String cell) {
    if (cell.isEmpty) {
      return false;
    }
    if (cell.trim() != cell) {
      return true;
    }
    for (var i = 0; i < cell.length; i++) {
      final cu = cell.codeUnitAt(i);
      if (cu == 0x2C || cu == 0x22 || cu == 0x0D || cu == 0x0A) {
        return true;
      }
    }
    return false;
  }

  @override
  CsvDecodeResult decodeCsvBytes(
    Uint8List bytes, {
    CsvEncoding? forcedEncoding,
  }) {
    final hasBom = _hasUtf8Bom(bytes);
    late final String text;
    late final CsvEncoding usedEncoding;
    late final bool hadUtf8Bom;
    late final bool fellBackToGbk;

    if (forcedEncoding == CsvEncoding.utf8) {
      final payload = hasBom ? Uint8List.sublistView(bytes, 3) : bytes;
      text = _decodeStrictUtf8(payload);
      usedEncoding = CsvEncoding.utf8;
      hadUtf8Bom = hasBom;
      fellBackToGbk = false;
    } else if (forcedEncoding == CsvEncoding.gbk) {
      text = _decodeStrictGbk(bytes);
      usedEncoding = CsvEncoding.gbk;
      hadUtf8Bom = false;
      fellBackToGbk = false;
    } else {
      final payload = hasBom ? Uint8List.sublistView(bytes, 3) : bytes;
      try {
        text = _strictUtf8Decoder.convert(payload);
        usedEncoding = CsvEncoding.utf8;
        hadUtf8Bom = hasBom;
        fellBackToGbk = false;
      } on FormatException {
        text = _decodeStrictGbk(bytes);
        usedEncoding = CsvEncoding.gbk;
        hadUtf8Bom = false;
        fellBackToGbk = true;
      }
    }

    final parsed = _parseRfc4180(text);
    return CsvDecodeResult(
      rows: parsed.rows,
      rowLineNumbers: parsed.rowLineNumbers,
      usedEncoding: usedEncoding,
      hadUtf8Bom: hadUtf8Bom,
      fellBackToGbk: fellBackToGbk,
    );
  }

  bool _hasUtf8Bom(Uint8List bytes) {
    return bytes.length >= 3 &&
        bytes[0] == 0xEF &&
        bytes[1] == 0xBB &&
        bytes[2] == 0xBF;
  }

  String _decodeStrictUtf8(Uint8List bytes) {
    try {
      return _strictUtf8Decoder.convert(bytes);
    } on FormatException {
      throw const CsvFormatException(
        message: '文件不是有效的 UTF-8 编码，请切换编码或重新以 UTF-8 CSV 保存后重试。',
        lineNumber: 1,
        recordIndex: 1,
        isEncodingError: true,
      );
    }
  }

  String _decodeStrictGbk(Uint8List bytes) {
    // Reject UTF-16BE BOM (0xFE 0xFF) which fast_gbk otherwise skips silently,
    // as 0xFF is never a valid GBK lead or trail byte.
    for (var i = 0; i < bytes.length; i++) {
      if (bytes[i] == 0xFF) {
        throw const CsvFormatException(
          message: '文件包含非法字节序列，无法按 GBK 编码解析。',
          lineNumber: 1,
          recordIndex: 1,
          isEncodingError: true,
        );
      }
    }
    try {
      return _strictGbkCodec.decode(bytes);
    } on FormatException {
      throw const CsvFormatException(
        message: '文件不是有效的 GBK 编码，请确认文件编码后重试。',
        lineNumber: 1,
        recordIndex: 1,
        isEncodingError: true,
      );
    }
  }

  ({List<List<String>> rows, List<int> rowLineNumbers}) _parseRfc4180(
    String text,
  ) {
    if (text.isEmpty) {
      return (rows: const <List<String>>[], rowLineNumbers: const <int>[]);
    }

    final rows = <List<String>>[];
    final rowLineNumbers = <int>[];
    final isPureEmptyRow = <bool>[];

    var currentRow = <String>[];
    final fieldBuffer = StringBuffer();

    var state = _FieldParseState.recordStart;
    var currentLine = 1;
    var recordStartLine = 1;
    var fieldStartLine = 1;
    var quoteStartLine = 1;

    void emitRecord({required bool pureEmpty}) {
      rows.add(currentRow);
      rowLineNumbers.add(recordStartLine);
      isPureEmptyRow.add(pureEmpty);
      currentRow = <String>[];
    }

    final length = text.length;
    for (var i = 0; i < length; i++) {
      final cu = text.codeUnitAt(i);

      switch (state) {
        case _FieldParseState.recordStart:
          recordStartLine = currentLine;
          fieldStartLine = currentLine;
          if (cu == 0x22) {
            quoteStartLine = currentLine;
            state = _FieldParseState.inQuotedField;
          } else if (cu == 0x2C) {
            currentRow.add('');
            fieldStartLine = currentLine;
            state = _FieldParseState.fieldStart;
          } else if (cu == 0x0D || cu == 0x0A) {
            if (cu == 0x0D && i + 1 < length && text.codeUnitAt(i + 1) == 0x0A) {
              i++;
            }
            currentRow.add('');
            emitRecord(pureEmpty: true);
            currentLine++;
            state = _FieldParseState.recordStart;
          } else {
            fieldBuffer.writeCharCode(cu);
            state = _FieldParseState.inUnquotedField;
          }

        case _FieldParseState.fieldStart:
          fieldStartLine = currentLine;
          if (cu == 0x22) {
            quoteStartLine = currentLine;
            state = _FieldParseState.inQuotedField;
          } else if (cu == 0x2C) {
            currentRow.add('');
          } else if (cu == 0x0D || cu == 0x0A) {
            if (cu == 0x0D && i + 1 < length && text.codeUnitAt(i + 1) == 0x0A) {
              i++;
            }
            currentRow.add('');
            emitRecord(pureEmpty: false);
            currentLine++;
            state = _FieldParseState.recordStart;
          } else {
            fieldBuffer.writeCharCode(cu);
            state = _FieldParseState.inUnquotedField;
          }

        case _FieldParseState.inUnquotedField:
          if (cu == 0x2C) {
            currentRow.add(fieldBuffer.toString());
            fieldBuffer.clear();
            fieldStartLine = currentLine;
            state = _FieldParseState.fieldStart;
          } else if (cu == 0x0D || cu == 0x0A) {
            if (cu == 0x0D && i + 1 < length && text.codeUnitAt(i + 1) == 0x0A) {
              i++;
            }
            currentRow.add(fieldBuffer.toString());
            fieldBuffer.clear();
            emitRecord(pureEmpty: false);
            currentLine++;
            state = _FieldParseState.recordStart;
          } else if (cu == 0x22) {
            throw CsvFormatException(
              message: '非引号包裹字段内出现未转义的双引号。',
              lineNumber: fieldStartLine,
              recordIndex: rows.length + 1,
            );
          } else {
            fieldBuffer.writeCharCode(cu);
          }

        case _FieldParseState.inQuotedField:
          if (cu == 0x22) {
            if (i + 1 < length && text.codeUnitAt(i + 1) == 0x22) {
              fieldBuffer.writeCharCode(0x22);
              i++;
            } else {
              state = _FieldParseState.afterClosingQuote;
            }
          } else if (cu == 0x0D) {
            if (i + 1 < length && text.codeUnitAt(i + 1) == 0x0A) {
              fieldBuffer.write('\r\n');
              i++;
            } else {
              fieldBuffer.writeCharCode(0x0D);
            }
            currentLine++;
          } else if (cu == 0x0A) {
            fieldBuffer.writeCharCode(0x0A);
            currentLine++;
          } else {
            fieldBuffer.writeCharCode(cu);
          }

        case _FieldParseState.afterClosingQuote:
          if (cu == 0x2C) {
            currentRow.add(fieldBuffer.toString());
            fieldBuffer.clear();
            fieldStartLine = currentLine;
            state = _FieldParseState.fieldStart;
          } else if (cu == 0x0D || cu == 0x0A) {
            if (cu == 0x0D && i + 1 < length && text.codeUnitAt(i + 1) == 0x0A) {
              i++;
            }
            currentRow.add(fieldBuffer.toString());
            fieldBuffer.clear();
            emitRecord(pureEmpty: false);
            currentLine++;
            state = _FieldParseState.recordStart;
          } else {
            throw CsvFormatException(
              message: '闭合双引号后紧邻非法字符，仅允许逗号或换行。',
              lineNumber: quoteStartLine,
              recordIndex: rows.length + 1,
            );
          }
      }
    }

    switch (state) {
      case _FieldParseState.recordStart:
        break;
      case _FieldParseState.fieldStart:
        currentRow.add('');
        emitRecord(pureEmpty: false);
      case _FieldParseState.inUnquotedField:
      case _FieldParseState.afterClosingQuote:
        currentRow.add(fieldBuffer.toString());
        fieldBuffer.clear();
        emitRecord(pureEmpty: false);
      case _FieldParseState.inQuotedField:
        throw CsvFormatException(
          message: 'CSV 引号未闭合即到达文件末尾。',
          lineNumber: quoteStartLine,
          recordIndex: rows.length + 1,
        );
    }

    while (rows.isNotEmpty && isPureEmptyRow.last) {
      rows.removeLast();
      rowLineNumbers.removeLast();
      isPureEmptyRow.removeLast();
    }

    return (rows: rows, rowLineNumbers: rowLineNumbers);
  }
}
