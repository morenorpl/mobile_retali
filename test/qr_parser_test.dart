import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_retali/services/api_service.dart';
import 'package:mobile_retali/services/qr_parser.dart';

void main() {
  // ===========================================================
  // KOPER — JSON
  // ===========================================================
  group('QrParser.parseKoperQr (JSON)', () {
    test('accepts valid JSON with no_urutan', () {
      const raw =
          '{"no_urutan": 1, "kode_koper": "KPR-126-001", "nama_pemilik": "Ahmad Dahlan", "nomor_telepon": "081234567801", "kloter": "Kloter 126"}';
      final parsed = QrParser.parseKoperQr(raw);

      expect(parsed.noUrutan, 1);
      expect(parsed.kodeKoper, 'KPR-126-001');
      expect(parsed.namaPemilik, 'Ahmad Dahlan');
      expect(parsed.nomorTelepon, '081234567801');
      expect(parsed.kloter, 'Kloter 126');
    });

    test('accepts numeric string no_urutan in JSON', () {
      const raw = '{"no_urutan": "12", "koper_code": "KPR-126-012"}';
      final parsed = QrParser.parseKoperQr(raw);

      expect(parsed.noUrutan, 12);
      expect(parsed.kodeKoper, 'KPR-126-012');
      expect(parsed.namaPemilik, '-');
      expect(parsed.nomorTelepon, '-');
      expect(parsed.kloter, isNull);
    });

    test('rejects JSON koper missing no_urutan', () {
      const raw =
          '{"kode_koper": "KPR-126-001", "nama_pemilik": "Ahmad Dahlan", "nomor_telepon": "081234567801", "kloter": "Kloter 126"}';
      expect(
        () => QrParser.parseKoperQr(raw),
        throwsA(isA<QrParseException>()),
      );
    });

    test('rejects JSON koper with invalid no_urutan values', () {
      for (final badValue in ['null', '""', '"abc"', '0', '-1']) {
        final raw = '{"no_urutan": $badValue, "kode_koper": "KPR-126-001"}';
        expect(
          () => QrParser.parseKoperQr(raw),
          throwsA(isA<QrParseException>()),
          reason: 'Should reject no_urutan=$badValue',
        );
      }
    });

    test('rejects JSON koper missing kode_koper', () {
      const raw = '{"no_urutan": 1, "nama_pemilik": "Ahmad Dahlan"}';
      expect(
        () => QrParser.parseKoperQr(raw),
        throwsA(isA<QrParseException>()),
      );
    });
  });

  // ===========================================================
  // KOPER — PIPE-DELIMITED (5-field with no_urutan)
  // ===========================================================
  group('QrParser.parseKoperQr (pipe-delimited)', () {
    test('accepts 5-field pipe-delimited koper with no_urutan', () {
      const raw = '1 | KPR-126-001 | Ahmad Dahlan | 081234567801 | Kloter 126';
      final parsed = QrParser.parseKoperQr(raw);

      expect(parsed.noUrutan, 1);
      expect(parsed.kodeKoper, 'KPR-126-001');
      expect(parsed.namaPemilik, 'Ahmad Dahlan');
      expect(parsed.nomorTelepon, '081234567801');
      expect(parsed.kloter, 'Kloter 126');
    });

    test('accepts 5-field pipe-delimited koper with large no_urutan', () {
      const raw = '99 | KPR-200-099 | Budi Santoso | 081299998888 | Kloter 200';
      final parsed = QrParser.parseKoperQr(raw);

      expect(parsed.noUrutan, 99);
      expect(parsed.kodeKoper, 'KPR-200-099');
      expect(parsed.namaPemilik, 'Budi Santoso');
      expect(parsed.nomorTelepon, '081299998888');
      expect(parsed.kloter, 'Kloter 200');
    });

    test('accepts 5-field pipe-delimited koper with empty optional fields', () {
      const raw = '3 | KPR-126-003 |  |  | ';
      final parsed = QrParser.parseKoperQr(raw);

      expect(parsed.noUrutan, 3);
      expect(parsed.kodeKoper, 'KPR-126-003');
      expect(parsed.namaPemilik, '-');
      expect(parsed.nomorTelepon, '-');
      expect(parsed.kloter, isNull);
    });

    test('rejects OLD 4-field pipe-delimited koper (no no_urutan)', () {
      const raw = 'KPR-126-001 | Ahmad Dahlan | 081234567801 | Kloter 126';
      expect(
        () => QrParser.parseKoperQr(raw),
        throwsA(isA<QrParseException>()),
      );
    });

    test('rejects pipe-delimited with 0 or negative no_urutan', () {
      const rawZero = '0 | KPR-126-001 | Ahmad | 08123 | Kloter 126';
      expect(() => QrParser.parseKoperQr(rawZero), throwsA(isA<QrParseException>()));

      const rawNeg = '-1 | KPR-126-001 | Ahmad | 08123 | Kloter 126';
      expect(() => QrParser.parseKoperQr(rawNeg), throwsA(isA<QrParseException>()));
    });

    test('rejects pipe-delimited with non-numeric first field', () {
      const raw = 'abc | KPR-126-001 | Ahmad | 08123 | Kloter 126';
      expect(() => QrParser.parseKoperQr(raw), throwsA(isA<QrParseException>()));
    });
  });

  // ===========================================================
  // PASSPORT — JSON
  // ===========================================================
  group('QrParser.parsePassportQr (JSON)', () {
    test('accepts valid JSON with no_urutan', () {
      const raw =
          '{"no_urutan": 5, "passport_number": "A1234567", "owner_name": "Siti Aminah", "phone": "081234567890", "kloter": "Kloter 126"}';
      final parsed = QrParser.parsePassportQr(raw);

      expect(parsed.noUrutan, 5);
      expect(parsed.passportNumber, 'A1234567');
      expect(parsed.ownerName, 'Siti Aminah');
      expect(parsed.phone, '081234567890');
      expect(parsed.kloter, 'Kloter 126');
    });

    test('rejects JSON passport missing no_urutan', () {
      const raw =
          '{"passport_number": "A1234567", "owner_name": "Siti Aminah", "phone": "081234567890", "kloter": "Kloter 126"}';
      expect(
        () => QrParser.parsePassportQr(raw),
        throwsA(isA<QrParseException>()),
      );
    });

    test('rejects JSON passport missing passport_number', () {
      const raw = '{"no_urutan": 5, "owner_name": "Siti Aminah"}';
      expect(
        () => QrParser.parsePassportQr(raw),
        throwsA(isA<QrParseException>()),
      );
    });
  });

  // ===========================================================
  // PASSPORT — PIPE-DELIMITED (5-field with no_urutan)
  // ===========================================================
  group('QrParser.parsePassportQr (pipe-delimited)', () {
    test('accepts 5-field pipe-delimited passport with no_urutan', () {
      const raw = '5 | A1234567 | Siti Aminah | 081234567890 | Kloter 126';
      final parsed = QrParser.parsePassportQr(raw);

      expect(parsed.noUrutan, 5);
      expect(parsed.passportNumber, 'A1234567');
      expect(parsed.ownerName, 'Siti Aminah');
      expect(parsed.phone, '081234567890');
      expect(parsed.kloter, 'Kloter 126');
    });

    test('accepts 5-field pipe-delimited passport with empty optional fields', () {
      const raw = '7 | B9876543 |  |  | ';
      final parsed = QrParser.parsePassportQr(raw);

      expect(parsed.noUrutan, 7);
      expect(parsed.passportNumber, 'B9876543');
      expect(parsed.ownerName, '-');
      expect(parsed.phone, '-');
      expect(parsed.kloter, isNull);
    });

    test('rejects OLD 4-field pipe-delimited passport (no no_urutan)', () {
      const raw = 'A1234567 | Siti Aminah | 081234567890 | Kloter 126';
      expect(
        () => QrParser.parsePassportQr(raw),
        throwsA(isA<QrParseException>()),
      );
    });

    test('rejects pipe-delimited passport with invalid no_urutan', () {
      const raw = '0 | A1234567 | Siti | 08123 | Kloter 126';
      expect(() => QrParser.parsePassportQr(raw), throwsA(isA<QrParseException>()));
    });
  });

  // ===========================================================
  // CROSS-FORMAT DETECTION (isPipeKoper / isPipePassport)
  // ===========================================================
  group('QrParser pipe detection', () {
    test('isPipeKoper detects 5-field koper pipe', () {
      expect(QrParser.isPipeKoper('1 | KPR-126-001 | Ahmad | 08123 | Kloter 126'), isTrue);
      expect(QrParser.isPipeKoper('1 | A1234567 | Ahmad | 08123 | Kloter 126'), isFalse);
      expect(QrParser.isPipeKoper('KPR-126-001 | Ahmad | 08123 | Kloter 126'), isFalse);
    });

    test('isPipePassport detects 5-field passport pipe', () {
      expect(QrParser.isPipePassport('1 | A1234567 | Siti | 08123 | Kloter 126'), isTrue);
      expect(QrParser.isPipePassport('1 | KPR-126-001 | Ahmad | 08123 | Kloter 126'), isFalse);
      expect(QrParser.isPipePassport('A1234567 | Siti | 08123 | Kloter 126'), isFalse);
    });
  });

  // ===========================================================
  // API-LEVEL VALIDATION
  // ===========================================================
  group('ApiService QR validation', () {
    test('storeScanFromRaw rejects old 4-field pipe and missing no_urutan', () async {
      final pipeRes = await ApiService.storeScanFromRaw(
        'KPR-126-001 | Ahmad Dahlan | 081234567801 | Kloter 126',
      );
      expect(pipeRes['status'], 'error');
      expect(pipeRes['code'], 400);

      final missingUrutanRes = await ApiService.storeScanFromRaw(
        '{"kode_koper": "KPR-126-001", "nama_pemilik": "Ahmad Dahlan"}',
      );
      expect(missingUrutanRes['status'], 'error');
      expect(missingUrutanRes['code'], 400);
    });

    test('scanPassport rejects old 4-field pipe and missing no_urutan', () async {
      final pipeRes = await ApiService.scanPassport(
        qrRaw: 'A1234567 | Ahmad Dahlan | 081234567801 | Kloter 126',
      );
      expect(pipeRes['status'], 'error');
      expect(pipeRes['code'], 400);

      final missingUrutanRes = await ApiService.scanPassport(
        qrRaw: '{"passport_number": "A1234567", "owner_name": "Ahmad Dahlan"}',
      );
      expect(missingUrutanRes['status'], 'error');
      expect(missingUrutanRes['code'], 400);
    });

    test('findDuplicateNoUrutanRow blocks same no_urutan in same kloter', () {
      final rows = [
        {
          'kode_koper': 'KPR-126-001',
          'no_urutan': 1,
          'kloter': 'Kloter 126',
          'scanned_by': 'user-1',
        },
      ];

      final dup = ApiService.findDuplicateNoUrutanRow(
        rows,
        targetKloter: 'Kloter 126',
        codeColumn: 'kode_koper',
        currentCode: 'KPR-126-099',
      );
      expect(dup, isNotNull);
      expect(dup!['kode_koper'], 'KPR-126-001');
    });

    test('findDuplicateNoUrutanRow allows same no_urutan in different kloter', () {
      final rows = [
        {
          'kode_koper': 'KPR-126-001',
          'no_urutan': 1,
          'kloter': 'Kloter 126',
          'scanned_by': 'user-1',
        },
      ];

      final dup = ApiService.findDuplicateNoUrutanRow(
        rows,
        targetKloter: 'Kloter 127',
        codeColumn: 'kode_koper',
        currentCode: 'KPR-127-001',
      );
      expect(dup, isNull);
    });

    test('findDuplicateNoUrutanRow ignores unscanned rows (scanned_by null)', () {
      final rows = [
        {
          'passport_number': 'B1234567',
          'no_urutan': 2,
          'kloter': 'Kloter 126',
          'scanned_by': null,
        },
      ];

      final dup = ApiService.findDuplicateNoUrutanRow(
        rows,
        targetKloter: 'Kloter 126',
        codeColumn: 'passport_number',
        currentCode: 'B9999999',
      );
      expect(dup, isNull);
    });
  });
}
