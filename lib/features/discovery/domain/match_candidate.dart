import 'package:ortam_app/features/discovery/domain/discovery_mode.dart';

class MatchCandidate {
  const MatchCandidate({
    required this.id,
    required this.mode,
    required this.memberIds,
    required this.distanceKm,
    required this.compatibilityScore,
  });

  final String id;
  final DiscoveryMode mode;
  final List<String> memberIds;
  final double distanceKm;
  final int compatibilityScore;
}
