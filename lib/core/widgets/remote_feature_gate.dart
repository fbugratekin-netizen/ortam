import 'package:flutter/material.dart';
import 'package:ortam_app/core/services/firebase_observability_service.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';

class RemoteFeatureGate extends StatelessWidget {
  const RemoteFeatureGate({
    required this.enabled,
    required this.featureName,
    required this.child,
    super.key,
  });

  final bool Function() enabled;
  final String featureName;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: AppFeatureFlags.changes,
      builder: (context, _, __) {
        if (!AppFeatureFlags.maintenanceMode && enabled()) return child;
        final message = AppFeatureFlags.maintenanceMode
            ? AppFeatureFlags.maintenanceMessage
            : '$featureName şu anda kısa süreliğine kullanılamıyor.';
        return Scaffold(
          appBar: AppBar(backgroundColor: Colors.transparent),
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: OrtamColors.surface,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: OrtamColors.border),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.construction_rounded, size: 48),
                    const SizedBox(height: 16),
                    Text(
                      AppFeatureFlags.maintenanceMode
                          ? 'Bakım çalışması'
                          : '$featureName geçici olarak kapalı',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(message, textAlign: TextAlign.center),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
