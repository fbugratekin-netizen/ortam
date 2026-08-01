import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:ortam_app/core/router/app_router.dart';
import 'package:ortam_app/core/config/app_environment.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';
import 'package:ortam_app/core/theme/ortam_theme.dart';
import 'package:ortam_app/features/calls/presentation/incoming_call_gate.dart';

class OrtamApp extends StatefulWidget {
  const OrtamApp({super.key});

  @override
  State<OrtamApp> createState() => _OrtamAppState();
}

class _OrtamAppState extends State<OrtamApp> {
  late final router = createAppRouter();

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: AppEnvironment.isProduction ? 'ORTAM' : 'ORTAM (${AppEnvironment.name})',
      debugShowCheckedModeBanner: false,
      locale: const Locale('tr', 'TR'),
      supportedLocales: const [Locale('tr', 'TR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: OrtamTheme.dark,
      routerConfig: router,
      builder: (context, child) {
        return IncomingCallGate(
          navigatorKey: appRootNavigatorKey,
          child: ColoredBox(
            color: OrtamColors.webCanvas,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: child ?? const SizedBox.shrink(),
              ),
            ),
          ),
        );
      },
    );
  }
}
