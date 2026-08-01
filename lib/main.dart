import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:ortam_app/app/ortam_app.dart';
import 'package:ortam_app/core/config/supabase_bootstrap.dart';
import 'package:ortam_app/core/services/live_services_bootstrap.dart';
import 'package:ortam_app/core/services/firebase_observability_service.dart';

void main() {
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    usePathUrlStrategy();
    await FirebaseObservabilityService.initialize();
    FlutterError.onError = FirebaseObservabilityService.recordFlutterError;
    PlatformDispatcher.instance.onError =
        FirebaseObservabilityService.recordPlatformError;
    await SupabaseBootstrap.initialize();
    await LiveServicesBootstrap.initialize();

    runApp(
      const ProviderScope(
        child: OrtamApp(),
      ),
    );
  }, (error, stack) {
    unawaited(FirebaseObservabilityService.recordError(
      error,
      stack,
      fatal: true,
      reason: 'uncaught_zone_error',
    ));
  });
}
