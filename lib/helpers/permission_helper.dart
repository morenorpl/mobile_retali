import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';

class ScanPermissionResult {
  final bool cameraGranted;
  final bool locationGranted;
  final bool cameraPermanentlyDenied;
  final bool locationPermanentlyDenied;
  final bool locationServiceEnabled;

  const ScanPermissionResult({
    required this.cameraGranted,
    required this.locationGranted,
    this.cameraPermanentlyDenied = false,
    this.locationPermanentlyDenied = false,
    this.locationServiceEnabled = true,
  });

  bool get allGranted =>
      cameraGranted && locationGranted && locationServiceEnabled;

  bool get hasPermanentDenial =>
      (!cameraGranted && cameraPermanentlyDenied) ||
      (!locationGranted && locationPermanentlyDenied);
}

class PermissionHelper {
  static Future<bool> requestCameraPermission() async {
    if (kIsWeb) return true;
    try {
      if (!Platform.isAndroid && !Platform.isIOS) {
        return true;
      }
      var status = await Permission.camera.status;
      if (!status.isGranted) {
        status = await Permission.camera.request();
      }
      return status.isGranted;
    } catch (_) {
      return true;
    }
  }

  static Future<bool> requestLocationPermission() async {
    if (kIsWeb) {
      try {
        var perm = await Geolocator.checkPermission();
        if (perm == LocationPermission.denied) {
          perm = await Geolocator.requestPermission();
        }
        return perm == LocationPermission.always ||
            perm == LocationPermission.whileInUse;
      } catch (_) {
        return false;
      }
    }
    try {
      if (!Platform.isAndroid && !Platform.isIOS) {
        return true;
      }
      var status = await Permission.locationWhenInUse.status;
      if (!status.isGranted) {
        status = await Permission.locationWhenInUse.request();
      }
      return status.isGranted;
    } catch (_) {
      return false;
    }
  }

  static Future<ScanPermissionResult> checkScanPermissions() async {
    if (kIsWeb) {
      try {
        final serviceEnabled = await Geolocator.isLocationServiceEnabled();
        final perm = await Geolocator.checkPermission();
        final granted = perm == LocationPermission.always ||
            perm == LocationPermission.whileInUse;
        return ScanPermissionResult(
          cameraGranted: true,
          locationGranted: granted,
          locationPermanentlyDenied: perm == LocationPermission.deniedForever,
          locationServiceEnabled: serviceEnabled,
        );
      } catch (_) {
        return const ScanPermissionResult(
          cameraGranted: true,
          locationGranted: false,
          locationServiceEnabled: false,
        );
      }
    }

    try {
      if (!Platform.isAndroid && !Platform.isIOS) {
        return const ScanPermissionResult(
          cameraGranted: true,
          locationGranted: true,
          locationServiceEnabled: true,
        );
      }

      final cameraStatus = await Permission.camera.status;
      final locationStatus = await Permission.locationWhenInUse.status;
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();

      return ScanPermissionResult(
        cameraGranted: cameraStatus.isGranted,
        locationGranted: locationStatus.isGranted,
        cameraPermanentlyDenied:
            cameraStatus.isPermanentlyDenied || cameraStatus.isRestricted,
        locationPermanentlyDenied:
            locationStatus.isPermanentlyDenied || locationStatus.isRestricted,
        locationServiceEnabled: serviceEnabled,
      );
    } catch (_) {
      return const ScanPermissionResult(
        cameraGranted: false,
        locationGranted: false,
        locationServiceEnabled: false,
      );
    }
  }

  static Future<ScanPermissionResult> requestScanPermissions() async {
    if (kIsWeb) {
      try {
        final serviceEnabled = await Geolocator.isLocationServiceEnabled();
        var perm = await Geolocator.checkPermission();
        if (perm == LocationPermission.denied) {
          perm = await Geolocator.requestPermission();
        }
        final granted = perm == LocationPermission.always ||
            perm == LocationPermission.whileInUse;
        return ScanPermissionResult(
          cameraGranted: true,
          locationGranted: granted,
          locationPermanentlyDenied: perm == LocationPermission.deniedForever,
          locationServiceEnabled: serviceEnabled,
        );
      } catch (_) {
        return const ScanPermissionResult(
          cameraGranted: true,
          locationGranted: false,
          locationServiceEnabled: false,
        );
      }
    }

    try {
      if (!Platform.isAndroid && !Platform.isIOS) {
        return const ScanPermissionResult(
          cameraGranted: true,
          locationGranted: true,
          locationServiceEnabled: true,
        );
      }

      var cameraStatus = await Permission.camera.status;
      var locationStatus = await Permission.locationWhenInUse.status;

      final toRequest = <Permission>[];
      if (!cameraStatus.isGranted &&
          !cameraStatus.isPermanentlyDenied &&
          !cameraStatus.isRestricted) {
        toRequest.add(Permission.camera);
      }
      if (!locationStatus.isGranted &&
          !locationStatus.isPermanentlyDenied &&
          !locationStatus.isRestricted) {
        toRequest.add(Permission.locationWhenInUse);
      }

      if (toRequest.isNotEmpty) {
        final results = await toRequest.request();
        cameraStatus = results[Permission.camera] ?? cameraStatus;
        locationStatus = results[Permission.locationWhenInUse] ?? locationStatus;
      }

      final serviceEnabled = await Geolocator.isLocationServiceEnabled();

      return ScanPermissionResult(
        cameraGranted: cameraStatus.isGranted,
        locationGranted: locationStatus.isGranted,
        cameraPermanentlyDenied:
            cameraStatus.isPermanentlyDenied || cameraStatus.isRestricted,
        locationPermanentlyDenied:
            locationStatus.isPermanentlyDenied || locationStatus.isRestricted,
        locationServiceEnabled: serviceEnabled,
      );
    } catch (_) {
      return const ScanPermissionResult(
        cameraGranted: false,
        locationGranted: false,
        locationServiceEnabled: false,
      );
    }
  }

  static Future<bool> openSettings() => openAppSettings();

  static Future<bool> openLocationSettings() =>
      Geolocator.openLocationSettings();
}
