enum PlusBillingPeriod { monthly, yearly }

class PlusEntitlement {
  const PlusEntitlement({
    required this.isActive,
    required this.period,
    this.startedAtEpoch,
    this.expiresAtEpoch,
    this.isPreview = false,
  });

  final bool isActive;
  final PlusBillingPeriod period;
  final int? startedAtEpoch;
  final int? expiresAtEpoch;
  final bool isPreview;

  static const inactive = PlusEntitlement(
    isActive: false,
    period: PlusBillingPeriod.monthly,
  );

  Map<String, Object?> toJson() => {
        'isActive': isActive,
        'period': period.name,
        'startedAtEpoch': startedAtEpoch,
        'expiresAtEpoch': expiresAtEpoch,
        'isPreview': isPreview,
      };

  factory PlusEntitlement.fromJson(Map<String, Object?> json) {
    final rawPeriod =
        json['period'] as String? ?? PlusBillingPeriod.monthly.name;
    return PlusEntitlement(
      isActive: json['isActive'] as bool? ?? false,
      period: PlusBillingPeriod.values.firstWhere(
        (item) => item.name == rawPeriod,
        orElse: () => PlusBillingPeriod.monthly,
      ),
      startedAtEpoch: (json['startedAtEpoch'] as num?)?.toInt(),
      expiresAtEpoch: (json['expiresAtEpoch'] as num?)?.toInt(),
      isPreview: json['isPreview'] as bool? ?? false,
    );
  }
}
