import 'dart:async';

import 'package:geolocator/geolocator.dart';
import 'package:ortam_app/core/backend/backend_mode.dart';

abstract final class ProfileLocationService {
  static Timer? _timer;

  static Future<void> enableAndSync() async {
    if (!await BackendMode.isLive()) return;
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw StateError('Cihaz konum hizmeti kapalı.');
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      throw StateError('Konum izni verilmedi.');
    }
    await syncIfPermitted();
    startPeriodicSync();
  }

  static Future<void> syncIfPermitted() async {
    if (!await BackendMode.isLive()) return;
    final permission = await Geolocator.checkPermission();
    if (permission != LocationPermission.whileInUse &&
        permission != LocationPermission.always) {
      return;
    }
    final position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.medium,
        timeLimit: Duration(seconds: 15),
      ),
    );
    await BackendMode.client.rpc('update_my_location', params: {
      'target_latitude': position.latitude,
      'target_longitude': position.longitude,
      'target_accuracy_m': position.accuracy.round().clamp(0, 50000),
    });
  }

  static void startPeriodicSync() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(minutes: 15), (_) {
      unawaited(syncIfPermitted().catchError((_) {}));
    });
  }

  static Future<void> disableAndClear() async {
    _timer?.cancel();
    _timer = null;
    if (await BackendMode.isLive()) {
      await BackendMode.client.rpc('clear_my_location');
    }
  }

  static void dispose() {
    _timer?.cancel();
    _timer = null;
  }
}
