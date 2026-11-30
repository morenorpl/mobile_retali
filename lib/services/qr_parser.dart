import 'dart:convert';

class ParsedKoperQr {
  final int noUrutan;
  final String kodeKoper;
  final String namaPemilik;
  final String nomorTelepon;
  final String? kloter;

  const ParsedKoperQr({
    required this.noUrutan,
    required this.kodeKoper,
    required this.namaPemilik,
    required this.nomorTelepon,
    this.kloter,
  });
}

class ParsedPassportQr {
  final int noUrutan;
  final String passportNumber;
  final String ownerName;
  final String phone;
  final String? kloter;

  const ParsedPassportQr({
    required this.noUrutan,
    required this.passportNumber,
    required this.ownerName,
    required this.phone,
    this.kloter,
  });
}

class QrParseException implements Exception {
  final String message;

  const QrParseException(this.message);

  @override
  String toString() => message;
}

class QrParser {
  static Map<dynamic, dynamic>? _decodeJsonMap(String raw) {
    try {
      final decoded = jsonDecode(raw.trim());
      if (decoded is Map) {
        return decoded;
      }
    } catch (_) {}
    return null;
  }

  static int? extractNoUrutan(Map<dynamic, dynamic> jsonMap) {
    final raw = jsonMap['no_urutan'] ?? jsonMap['nourutan'] ?? jsonMap['urutan'];
    if (raw == null) return null;
    if (raw is int) return raw > 0 ? raw : null;
    final parsed = int.tryParse(raw.toString().trim());
    if (parsed == null || parsed <= 0) return null;
    return parsed;
  }

  static String _firstNonEmpty(Map<dynamic, dynamic> jsonMap, List<String> keys) {
    for (final key in keys) {
      final val = jsonMap[key];
      if (val != null) {
        final s = val.toString().trim();
        if (s.isNotEmpty) return s;
      }
    }
    return '';
  }

  static String? _extractKloter(Map<dynamic, dynamic> jsonMap) {
    final kVal = _firstNonEmpty(
      jsonMap,
      const ['kloter', 'kloter_name', 'nama_kloter', 'kloterName'],
    );
    if (kVal.isEmpty || kVal == '-') return null;
    return kVal;
  }

  static bool isJsonPassport(String raw) {
    final j = _decodeJsonMap(raw);
    if (j == null) return false;
    return j.containsKey('passport') ||
        j.containsKey('passport_number') ||
        j.containsKey('passportNumber') ||
        j.containsKey('no_paspor') ||
        j.containsKey('nomor_paspor');
  }

  static bool isJsonKoper(String raw) {
    final j = _decodeJsonMap(raw);
    if (j == null) return false;
    return j.containsKey('kode_koper') ||
        j.containsKey('koper_code') ||
        j.containsKey('koper') ||
        j.containsKey('kode');
  }

  static bool isLegacyPassportPattern(String raw) {
    final first = raw.split('|').first.trim();
    return RegExp(r'^[A-Z]{1,2}[0-9]{6,9}$', caseSensitive: false).hasMatch(first);
  }

  // =========================================================
  // PIPE-DELIMITED HELPERS (5-field with no_urutan)
  // Format: no_urutan | code | nama | telepon | kloter
  // =========================================================

  static final _passportPattern =
      RegExp(r'^[A-Z]{1,2}[0-9]{6,9}$', caseSensitive: false);

  /// Splits a pipe-delimited string into exactly 5 trimmed parts.
  /// Returns null if the string does not have exactly 5 pipe-separated fields
  /// or if the first field is not a valid positive integer (no_urutan).
  static List<String>? _splitPipe5(String raw) {
    final parts = raw.split('|').map((s) => s.trim()).toList();
    if (parts.length != 5) return null;
    final noUrutan = int.tryParse(parts[0]);
    if (noUrutan == null || noUrutan <= 0) return null;
    if (parts[1].isEmpty) return null;
    return parts;
  }

  /// Returns true if [raw] is a 5-field pipe-delimited string whose
  /// second field looks like a passport number (e.g. A1234567).
  static bool isPipePassport(String raw) {
    final parts = _splitPipe5(raw);
    if (parts == null) return false;
    return _passportPattern.hasMatch(parts[1]);
  }

  /// Returns true if [raw] is a 5-field pipe-delimited string whose
  /// second field does NOT look like a passport number (i.e. it's a koper code).
  static bool isPipeKoper(String raw) {
    final parts = _splitPipe5(raw);
    if (parts == null) return false;
    return !_passportPattern.hasMatch(parts[1]);
  }

  // =========================================================
  // PARSE KOPER QR
  // Accepts:  JSON  or  5-field pipe-delimited
  // Both require a valid positive integer no_urutan.
  // =========================================================

  /// Parses and validates a Koper QR payload.
  /// Accepts JSON **or** a 5-field pipe-delimited string:
  ///   `no_urutan | kode_koper | nama_pemilik | nomor_telepon | kloter`
  /// Both formats require a valid positive integer `no_urutan`.
  static ParsedKoperQr parseKoperQr(String raw) {
    // --- Try JSON first ---
    final j = _decodeJsonMap(raw);
    if (j != null) {
      final noUrutan = extractNoUrutan(j);
      if (noUrutan == null) {
        throw const QrParseException(
          'QR koper ditolak: field no_urutan wajib ada dan berupa angka valid.',
        );
      }

      final kodeKoper = _firstNonEmpty(
        j,
        const ['kode_koper', 'koper_code', 'koper', 'code', 'kode'],
      );
      if (kodeKoper.isEmpty) {
        throw const QrParseException(
          'QR koper ditolak: kode_koper tidak ditemukan di dalam QR.',
        );
      }

      final namaPemilik = _firstNonEmpty(
        j,
        const ['nama_pemilik', 'owner_name', 'name', 'nama'],
      );
      final nomorTelepon = _firstNonEmpty(
        j,
        const ['nomor_telepon', 'owner_phone', 'phone', 'no_hp', 'telepon'],
      );

      return ParsedKoperQr(
        noUrutan: noUrutan,
        kodeKoper: kodeKoper,
        namaPemilik: namaPemilik.isNotEmpty ? namaPemilik : '-',
        nomorTelepon: nomorTelepon.isNotEmpty ? nomorTelepon : '-',
        kloter: _extractKloter(j),
      );
    }

    // --- Try 5-field pipe-delimited ---
    final parts = _splitPipe5(raw);
    if (parts != null && !_passportPattern.hasMatch(parts[1])) {
      final noUrutan = int.parse(parts[0]); // already validated by _splitPipe5
      return ParsedKoperQr(
        noUrutan: noUrutan,
        kodeKoper: parts[1],
        namaPemilik: parts[2].isNotEmpty ? parts[2] : '-',
        nomorTelepon: parts[3].isNotEmpty ? parts[3] : '-',
        kloter: (parts[4].isNotEmpty && parts[4] != '-') ? parts[4] : null,
      );
    }

    // --- Reject everything else ---
    throw const QrParseException(
      'Format QR koper tidak valid. Gunakan format:\n'
      '• JSON: {"no_urutan":1,"kode_koper":"KPR-…",…}\n'
      '• Pipe: 1 | KPR-126-001 | Nama | 08xx | Kloter 126',
    );
  }

  // =========================================================
  // PARSE PASSPORT QR
  // Accepts:  JSON  or  5-field pipe-delimited
  // Both require a valid positive integer no_urutan.
  // =========================================================

  /// Parses and validates a Passport QR payload.
  /// Accepts JSON **or** a 5-field pipe-delimited string:
  ///   `no_urutan | passport_number | owner_name | phone | kloter`
  /// Both formats require a valid positive integer `no_urutan`.
  static ParsedPassportQr parsePassportQr(String raw) {
    // --- Try JSON first ---
    final j = _decodeJsonMap(raw);
    if (j != null) {
      final noUrutan = extractNoUrutan(j);
      if (noUrutan == null) {
        throw const QrParseException(
          'QR paspor ditolak: field no_urutan wajib ada dan berupa angka valid.',
        );
      }

      final passportNumber = _firstNonEmpty(
        j,
        const [
          'passport_number',
          'passport',
          'passportNumber',
          'no_paspor',
          'nomor_paspor',
          'code',
        ],
      );
      if (passportNumber.isEmpty) {
        throw const QrParseException(
          'QR paspor ditolak: passport_number tidak ditemukan di dalam QR.',
        );
      }

      final ownerName = _firstNonEmpty(
        j,
        const ['owner_name', 'name', 'nama', 'nama_pemilik'],
      );
      final phone = _firstNonEmpty(
        j,
        const ['phone', 'owner_phone', 'nomor_telepon', 'no_hp', 'telepon'],
      );

      return ParsedPassportQr(
        noUrutan: noUrutan,
        passportNumber: passportNumber,
        ownerName: ownerName.isNotEmpty ? ownerName : '-',
        phone: phone.isNotEmpty ? phone : '-',
        kloter: _extractKloter(j),
      );
    }

    // --- Try 5-field pipe-delimited ---
    final parts = _splitPipe5(raw);
    if (parts != null && _passportPattern.hasMatch(parts[1])) {
      final noUrutan = int.parse(parts[0]); // already validated by _splitPipe5
      return ParsedPassportQr(
        noUrutan: noUrutan,
        passportNumber: parts[1],
        ownerName: parts[2].isNotEmpty ? parts[2] : '-',
        phone: parts[3].isNotEmpty ? parts[3] : '-',
        kloter: (parts[4].isNotEmpty && parts[4] != '-') ? parts[4] : null,
      );
    }

    // --- Reject everything else ---
    throw const QrParseException(
      'Format QR paspor tidak valid. Gunakan format:\n'
      '• JSON: {"no_urutan":1,"passport_number":"A1234567",…}\n'
      '• Pipe: 1 | A1234567 | Nama | 08xx | Kloter 126',
    );
  }
}
