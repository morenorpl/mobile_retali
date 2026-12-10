import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_retali/services/api_service.dart';

void main() {
  group('Scan ordering (no_urutan ascending from 1)', () {
    test('sorts koper numerically ascending when no_urutan is null and kode_koper is numeric', () {
      final rows = [
        {'id': 'a', 'kode_koper': '38', 'no_urutan': null, 'nama_pemilik': 'HILDAYATI'},
        {'id': 'b', 'kode_koper': '14', 'no_urutan': null, 'nama_pemilik': 'GUFRON'},
        {'id': 'c', 'kode_koper': '2', 'no_urutan': null, 'nama_pemilik': 'EXAMPLE'},
        {'id': 'd', 'kode_koper': '10', 'no_urutan': null, 'nama_pemilik': 'ROBIAH'},
        {'id': 'e', 'kode_koper': '1', 'no_urutan': null, 'nama_pemilik': 'SOPIAN'},
        {'id': 'f', 'kode_koper': '40', 'no_urutan': null, 'nama_pemilik': 'IKE'},
        {'id': 'g', 'kode_koper': '3', 'no_urutan': null, 'nama_pemilik': 'PRINSIS'},
      ];

      final sorted = ApiService.sortScanRecords(rows, isKoper: true);
      expect(
        sorted.map((e) => e['kode_koper']).toList(),
        ['1', '2', '3', '10', '14', '38', '40'],
      );
    });

    test('sorts mixed koper rows with and without explicit no_urutan cleanly in one sequence', () {
      final rows = [
        {'id': '1', 'kode_koper': '38', 'no_urutan': null},
        {'id': '2', 'kode_koper': '5', 'no_urutan': 5},
        {'id': '3', 'kode_koper': 'KPR-126-002', 'no_urutan': 2},
        {'id': '4', 'kode_koper': '1', 'no_urutan': null},
        {'id': '5', 'kode_koper': '6', 'no_urutan': 6},
        {'id': '6', 'kode_koper': '4', 'no_urutan': null},
      ];

      final sorted = ApiService.sortScanRecords(rows, isKoper: true);
      expect(
        sorted.map((e) => e['kode_koper']).toList(),
        ['1', 'KPR-126-002', '4', '5', '6', '38'],
      );
    });

    test('sorts paspor by no_urutan ascending from 1 and places unnumbered after', () {
      final rows = [
        {'id': '1', 'passport_number': 'B9999999', 'no_urutan': null},
        {'id': '2', 'passport_number': 'B0123456', 'no_urutan': 10},
        {'id': '3', 'passport_number': 'B2345678', 'no_urutan': 2},
        {'id': '4', 'passport_number': 'B1234567', 'no_urutan': 1},
        {'id': '5', 'passport_number': 'B1111111', 'no_urutan': null},
        {'id': '6', 'passport_number': 'B3456789', 'no_urutan': 3},
      ];

      final sorted = ApiService.sortScanRecords(rows, isKoper: false);
      expect(
        sorted.map((e) => e['passport_number']).toList(),
        ['B1234567', 'B2345678', 'B3456789', 'B0123456', 'B1111111', 'B9999999'],
      );
    });

    test('sorts alphanumeric kode_koper naturally when no_urutan is null', () {
      final rows = [
        {'id': '1', 'kode_koper': 'KPR-126-010', 'no_urutan': null},
        {'id': '2', 'kode_koper': 'KPR-126-002', 'no_urutan': null},
        {'id': '3', 'kode_koper': 'KPR-126-001', 'no_urutan': null},
      ];

      final sorted = ApiService.sortScanRecords(rows, isKoper: true);
      expect(
        sorted.map((e) => e['kode_koper']).toList(),
        ['KPR-126-001', 'KPR-126-002', 'KPR-126-010'],
      );
    });
  });
}
