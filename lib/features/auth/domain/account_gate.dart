enum AccountGateDestination {
  welcome,
  emailVerification,
  identityCompletion,
  onboarding,
  restricted,
  home,
}

class AccountGate {
  const AccountGate({
    required this.emailConfirmed,
    required this.identityComplete,
    required this.onboardingCompleted,
    required this.accountStatus,
    required this.legalCurrent,
    this.suspensionReason,
    this.suspendedUntil,
  });

  final bool emailConfirmed;
  final bool identityComplete;
  final bool onboardingCompleted;
  final String accountStatus;
  final bool legalCurrent;
  final String? suspensionReason;
  final DateTime? suspendedUntil;

  bool get isRestricted =>
      accountStatus == 'suspended' || accountStatus == 'banned';

  AccountGateDestination get destination {
    if (isRestricted) return AccountGateDestination.restricted;
    if (!emailConfirmed) return AccountGateDestination.emailVerification;
    if (!identityComplete || !legalCurrent) {
      return AccountGateDestination.identityCompletion;
    }
    if (!onboardingCompleted) {
      return AccountGateDestination.onboarding;
    }
    return AccountGateDestination.home;
  }

  factory AccountGate.fromJson(Map<String, Object?> json) => AccountGate(
        emailConfirmed: json['email_confirmed'] as bool? ?? false,
        identityComplete: json['identity_complete'] as bool? ?? false,
        onboardingCompleted: json['onboarding_completed'] as bool? ?? false,
        accountStatus: json['account_status'] as String? ?? 'suspended',
        legalCurrent: json['legal_current'] as bool? ?? false,
        suspensionReason: json['suspension_reason'] as String?,
        suspendedUntil: DateTime.tryParse(
          json['suspended_until'] as String? ?? '',
        ),
      );
}
