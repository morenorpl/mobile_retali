import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_retali/helpers/permission_helper.dart';
import 'package:mobile_retali/screens/scan_screen.dart';

void main() {
  group('ScanPermissionResult', () {
    test('allGranted is true only when camera, location, and GPS service are all active', () {
      expect(
        const ScanPermissionResult(
          cameraGranted: true,
          locationGranted: true,
          locationServiceEnabled: true,
        ).allGranted,
        isTrue,
      );

      expect(
        const ScanPermissionResult(
          cameraGranted: true,
          locationGranted: false,
          locationServiceEnabled: true,
        ).allGranted,
        isFalse,
      );

      expect(
        const ScanPermissionResult(
          cameraGranted: false,
          locationGranted: true,
          locationServiceEnabled: true,
        ).allGranted,
        isFalse,
      );

      expect(
        const ScanPermissionResult(
          cameraGranted: true,
          locationGranted: true,
          locationServiceEnabled: false,
        ).allGranted,
        isFalse,
      );
    });

    test('hasPermanentDenial reflects ungranted permanently denied permissions', () {
      expect(
        const ScanPermissionResult(
          cameraGranted: true,
          locationGranted: false,
          locationPermanentlyDenied: true,
        ).hasPermanentDenial,
        isTrue,
      );

      expect(
        const ScanPermissionResult(
          cameraGranted: false,
          locationGranted: true,
          cameraPermanentlyDenied: true,
        ).hasPermanentDenial,
        isTrue,
      );

      expect(
        const ScanPermissionResult(
          cameraGranted: true,
          locationGranted: true,
          locationPermanentlyDenied: false,
        ).hasPermanentDenial,
        isFalse,
      );
    });
  });

  group('ScanScreen permission gate', () {
    testWidgets('blocks scanner when both camera and location are denied', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: ScanScreen(
            requestPermissionsOverride: () async => const ScanPermissionResult(
              cameraGranted: false,
              locationGranted: false,
              locationServiceEnabled: true,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Izin Kamera & Lokasi Diperlukan'), findsOneWidget);
      expect(find.text('Izinkan Kamera & Lokasi'), findsOneWidget);
      expect(find.text('Akses Kamera'), findsOneWidget);
      expect(find.text('Akses Lokasi (GPS)'), findsOneWidget);
    });

    testWidgets('blocks scanner when camera is granted but location is denied', (tester) async {
      int requestCalls = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: ScanScreen(
            requestPermissionsOverride: () async {
              requestCalls++;
              return const ScanPermissionResult(
                cameraGranted: true,
                locationGranted: false,
                locationServiceEnabled: true,
              );
            },
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(requestCalls, 1);
      expect(find.text('Izin Lokasi Diperlukan'), findsOneWidget);
      expect(find.text('Izinkan Akses Lokasi'), findsOneWidget);
      expect(find.text('Diizinkan'), findsOneWidget);
      expect(find.text('Belum Diizinkan'), findsOneWidget);

      await tester.tap(find.text('Izinkan Akses Lokasi'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(requestCalls, 2);
    });

    testWidgets('blocks scanner when GPS service is disabled', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: ScanScreen(
            requestPermissionsOverride: () async => const ScanPermissionResult(
              cameraGranted: true,
              locationGranted: true,
              locationServiceEnabled: false,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Aktifkan Layanan Lokasi (GPS)'), findsOneWidget);
      expect(find.text('Aktifkan Lokasi (GPS)'), findsOneWidget);
      expect(find.text('GPS Nonaktif'), findsOneWidget);
      expect(find.text('Periksa Ulang Izin'), findsOneWidget);
    });

    testWidgets('shows open settings button when location is permanently denied', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: ScanScreen(
            requestPermissionsOverride: () async => const ScanPermissionResult(
              cameraGranted: true,
              locationGranted: false,
              locationPermanentlyDenied: true,
              locationServiceEnabled: true,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Izin Lokasi Diperlukan'), findsOneWidget);
      expect(find.text('Buka Pengaturan Aplikasi'), findsOneWidget);
      expect(find.text('Ditolak Permanen'), findsOneWidget);
    });
  });
}
