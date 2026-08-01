import 'package:ortam_app/core/config/supabase_bootstrap.dart';
import 'package:ortam_app/features/auth/data/demo_auth_repository.dart';
import 'package:ortam_app/features/auth/data/supabase_auth_repository.dart';
import 'package:ortam_app/features/auth/domain/auth_repository.dart';

abstract final class AuthRepositoryProvider {
  static AuthRepository create() {
    if (SupabaseBootstrap.isInitialized) {
      return SupabaseAuthRepository();
    }
    return DemoAuthRepository();
  }
}
