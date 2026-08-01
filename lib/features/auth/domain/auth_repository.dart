enum SignUpResult {
  authenticated,
  emailConfirmationRequired,
}

abstract interface class AuthRepository {
  Future<bool> hasSession();

  Future<void> signIn({
    required String email,
    required String password,
  });

  Future<SignUpResult> signUp({
    required String displayName,
    required String username,
    required DateTime birthDate,
    required String email,
    required String password,
    required String termsVersion,
    required String privacyVersion,
  });

  Future<void> resetPassword({required String email});

  Future<void> resendConfirmation({required String email});

  Future<void> updatePassword({required String password});

  Future<void> signInWithGoogle();

  Future<void> signInWithApple();

  Future<void> signOut();
}
