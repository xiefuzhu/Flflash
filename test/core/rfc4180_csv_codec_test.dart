import 'dart:convert';
import 'dart:typed_data';

import 'package:fast_gbk/fast_gbk.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mc00_flash/core/models/models.dart';
import 'package:mc00_flash/features/csv_exchange/rfc4180_csv_codec.dart';

void main() {
  const codec = Rfc4180CsvCodec();
  const gbkCodec = GbkCodec(allowMalformed: false);

  group('Rfc4180CsvCodec encodeCsvRows', () {
    test('prepends UTF-8 BOM by default and omits BOM when disabled', () {
      final rows = <List<String>>[
        <String>['front', 'back'],
        <String>['你好', '0012'],
      ];

      final withBom = codec.encodeCsvRows(rows);
      expect(withBom.sublist(0, 3), equals(<int>[0xEF, 0xBB, 0xBF]));

      final withoutBom = codec.encodeCsvRows(rows, includeUtf8Bom: false);
      expect(withoutBom.sublist(0, 3), isNot(equals(<int>[0xEF, 0xBB, 0xBF])));
      expect(utf8.decode(withoutBom), equals('front,back\r\n你好,0012\r\n'));
    });

    test(
      'uses CRLF row separator and quotes commas, quotes, newlines, and outer whitespace without numeric coercion',
      () {
        final rows = <List<String>>[
          kStandardCsvHeaders,
          <String>[
            'c-01',
            'd-01',
            '英语核心',
            'A, B, and "C"',
            '0012',
            '["高频","易错"]',
          ],
          <String>[
            'c-02',
            'd-01',
            '英语核心',
            ' leading space',
            'line1\nline2\r\nline3 ',
            '[]',
          ],
        ];

        final encoded = codec.encodeCsvRows(rows, includeUtf8Bom: false);
        final rawText = utf8.decode(encoded);

        expect(
          rawText,
          equals(
            'card_id,deck_id,deck,front,back,tags\r\n'
            'c-01,d-01,英语核心,"A, B, and ""C""",0012,"[""高频"",""易错""]"\r\n'
            'c-02,d-01,英语核心," leading space","line1\nline2\r\nline3 ",[]\r\n',
          ),
        );

        final decoded = codec.decodeCsvBytes(encoded);
        expect(decoded.rows, equals(rows));
        expect(decoded.rows[1][4], sameOrEqualsString('0012'));
      },
    );
  });

  group('Rfc4180CsvCodec decodeCsvBytes encoding & BOM', () {
    test('decodes UTF-8 with BOM and UTF-8 without BOM strictly', () {
      final sampleRows = <List<String>>[
        <String>['front', 'back'],
        <String>['中文题面', '0012'],
      ];

      final bomBytes = codec.encodeCsvRows(sampleRows, includeUtf8Bom: true);
      final bomResult = codec.decodeCsvBytes(bomBytes);
      expect(bomResult.hadUtf8Bom, isTrue);
      expect(bomResult.usedEncoding, CsvEncoding.utf8);
      expect(bomResult.fellBackToGbk, isFalse);
      expect(bomResult.rows, equals(sampleRows));
      expect(bomResult.rowLineNumbers, equals(<int>[1, 2]));

      final plainBytes = codec.encodeCsvRows(sampleRows, includeUtf8Bom: false);
      final plainResult = codec.decodeCsvBytes(plainBytes);
      expect(plainResult.hadUtf8Bom, isFalse);
      expect(plainResult.usedEncoding, CsvEncoding.utf8);
      expect(plainResult.fellBackToGbk, isFalse);
      expect(plainResult.rows, equals(sampleRows));
    });

    test('falls back to strict GBK automatically and supports forcedEncoding', () {
      const csvText = '正面,背面,标签\r\n计算机网络,0012,高频;必考\r\n';
      final gbkBytes = Uint8List.fromList(gbkCodec.encode(csvText));

      // Auto-detect: UTF-8 fails, falls back to GBK.
      final autoDecoded = codec.decodeCsvBytes(gbkBytes);
      expect(autoDecoded.usedEncoding, CsvEncoding.gbk);
      expect(autoDecoded.fellBackToGbk, isTrue);
      expect(autoDecoded.hadUtf8Bom, isFalse);
      expect(
        autoDecoded.rows,
        equals(<List<String>>[
          <String>['正面', '背面', '标签'],
          <String>['计算机网络', '0012', '高频;必考'],
        ]),
      );

      // Forced GBK: decodes directly without marking fallback.
      final forcedGbk = codec.decodeCsvBytes(
        gbkBytes,
        forcedEncoding: CsvEncoding.gbk,
      );
      expect(forcedGbk.usedEncoding, CsvEncoding.gbk);
      expect(forcedGbk.fellBackToGbk, isFalse);
      expect(forcedGbk.rows, equals(autoDecoded.rows));

      // Forced UTF-8 on GBK bytes: must throw encoding error.
      expect(
        () => codec.decodeCsvBytes(gbkBytes, forcedEncoding: CsvEncoding.utf8),
        throwsA(
          isA<CsvFormatException>()
              .having((e) => e.isEncodingError, 'isEncodingError', isTrue)
              .having((e) => e.lineNumber, 'lineNumber', 1)
              .having((e) => e.recordIndex, 'recordIndex', 1),
        ),
      );
    });

    test('throws CsvFormatException(isEncodingError: true) on illegal byte sequences', () {
      // Truncated single high byte is invalid in both UTF-8 and GBK.
      final truncated = Uint8List.fromList(<int>[0x61, 0x2C, 0x81]);
      expect(
        () => codec.decodeCsvBytes(truncated),
        throwsA(
          isA<CsvFormatException>()
              .having((e) => e.isEncodingError, 'isEncodingError', isTrue)
              .having((e) => e.lineNumber, 'lineNumber', 1)
              .having((e) => e.recordIndex, 'recordIndex', 1),
        ),
      );

      // 0x81 0x7F is invalid UTF-8 and excluded from GBK trail byte range.
      final invalidGbkPair = Uint8List.fromList(<int>[0x81, 0x7F]);
      expect(
        () => codec.decodeCsvBytes(invalidGbkPair),
        throwsA(
          isA<CsvFormatException>().having(
            (e) => e.isEncodingError,
            'isEncodingError',
            isTrue,
          ),
        ),
      );

      expect(
        () => codec.decodeCsvBytes(
          invalidGbkPair,
          forcedEncoding: CsvEncoding.gbk,
        ),
        throwsA(
          isA<CsvFormatException>().having(
            (e) => e.isEncodingError,
            'isEncodingError',
            isTrue,
          ),
        ),
      );

      // UTF-16BE BOM (0xFE 0xFF) must not be silently accepted as GBK.
      final utf16BeBytes = Uint8List.fromList(<int>[0xFE, 0xFF, 0x00, 0x61]);
      expect(
        () => codec.decodeCsvBytes(utf16BeBytes),
        throwsA(
          isA<CsvFormatException>().having(
            (e) => e.isEncodingError,
            'isEncodingError',
            isTrue,
          ),
        ),
      );
    });
  });

  group('Rfc4180CsvCodec RFC 4180 state machine & line numbers', () {
    test('handles CRLF, LF, and CR line endings and ignores trailing blank lines', () {
      const mixed = 'front,back\r\nq1,0012\nq2,0034\rq3,end\r\n\r\n';
      final result = codec.decodeCsvBytes(Uint8List.fromList(utf8.encode(mixed)));

      expect(
        result.rows,
        equals(<List<String>>[
          <String>['front', 'back'],
          <String>['q1', '0012'],
          <String>['q2', '0034'],
          <String>['q3', 'end'],
        ]),
      );
      expect(result.rowLineNumbers, equals(<int>[1, 2, 3, 4]));
    });

    test(
      'preserves multiline fields, commas, doubled quotes, and leading zeros while tracking physical rowLineNumbers',
      () {
        const csv =
            'card_id,front,back\r\n'
            '1,"第一行\n第二行\r\n第三行","含逗号, 与 ""双引号"""\r\n'
            '2,"单CR换行\r第二行",0012\r\n'
            '3,普通题面,0000\r\n';

        final result = codec.decodeCsvBytes(Uint8List.fromList(utf8.encode(csv)));
        expect(result.rows.length, 4);
        expect(result.rowLineNumbers, equals(<int>[1, 2, 5, 7]));
        expect(result.rows[1][1], equals('第一行\n第二行\r\n第三行'));
        expect(result.rows[1][2], equals('含逗号, 与 "双引号"'));
        expect(result.rows[2][1], equals('单CR换行\r第二行'));
        expect(result.rows[2][2], equals('0012'));
        expect(result.rows[3][2], equals('0000'));
      },
    );

    test('reports exact starting lineNumber and recordIndex on unclosed quote at EOF', () {
      const brokenCsv =
          'front,back\r\n'
          '"跨行题面1\n跨行题面2",答案1\r\n'
          '正常题面,0012\r\n'
          '"未闭合起点\n仍在引号内\n直到文件末尾';

      // Physical lines:
      // Line 1: header (record 1)
      // Line 2-3: multiline row (record 2)
      // Line 4: normal row (record 3)
      // Line 5-7: unclosed quote starting on line 5 (record 4)
      expect(
        () => codec.decodeCsvBytes(Uint8List.fromList(utf8.encode(brokenCsv))),
        throwsA(
          isA<CsvFormatException>()
              .having((e) => e.isEncodingError, 'isEncodingError', isFalse)
              .having((e) => e.lineNumber, 'lineNumber', 5)
              .having((e) => e.recordIndex, 'recordIndex', 4),
        ),
      );
    });

    test(
      'reports exact starting lineNumber and recordIndex on illegal character after closing quote and quote in unquoted field',
      () {
        const trailingGarbageCsv =
            'front,back\n'
            '"多行起始第2行\n第3行闭合"非法字符,答案\n';

        expect(
          () => codec.decodeCsvBytes(
            Uint8List.fromList(utf8.encode(trailingGarbageCsv)),
          ),
          throwsA(
            isA<CsvFormatException>()
                .having((e) => e.isEncodingError, 'isEncodingError', isFalse)
                .having((e) => e.lineNumber, 'lineNumber', 2)
                .having((e) => e.recordIndex, 'recordIndex', 2),
          ),
        );

        const midFieldQuoteCsv =
            'front,back\n'
            '正常,0012\n'
            '未包裹"引号,答案\n';

        expect(
          () => codec.decodeCsvBytes(
            Uint8List.fromList(utf8.encode(midFieldQuoteCsv)),
          ),
          throwsA(
            isA<CsvFormatException>()
                .having((e) => e.isEncodingError, 'isEncodingError', isFalse)
                .having((e) => e.lineNumber, 'lineNumber', 3)
                .having((e) => e.recordIndex, 'recordIndex', 3),
          ),
        );
      },
    );

    test('handles empty bytes, BOM-only bytes, and trailing empty fields cleanly', () {
      final emptyDecoded = codec.decodeCsvBytes(Uint8List(0));
      expect(emptyDecoded.rows, isEmpty);
      expect(emptyDecoded.rowLineNumbers, isEmpty);
      expect(emptyDecoded.hadUtf8Bom, isFalse);

      final bomOnlyDecoded = codec.decodeCsvBytes(
        Uint8List.fromList(<int>[0xEF, 0xBB, 0xBF]),
      );
      expect(bomOnlyDecoded.rows, isEmpty);
      expect(bomOnlyDecoded.hadUtf8Bom, isTrue);

      final trailingComma = codec.decodeCsvBytes(
        Uint8List.fromList(utf8.encode('a,b,')),
      );
      expect(trailingComma.rows, equals(<List<String>>[<String>['a', 'b', '']]));
      expect(trailingComma.rowLineNumbers, equals(<int>[1]));
    });
  });
}

Matcher sameOrEqualsString(String expected) =>
    predicate<String>((actual) => actual == expected, 'equals "$expected"');
