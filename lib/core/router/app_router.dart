import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:ortam_app/core/router/app_routes.dart';
import 'package:ortam_app/core/widgets/app_error_screen.dart';
import 'package:ortam_app/core/widgets/remote_feature_gate.dart';
import 'package:ortam_app/core/services/firebase_observability_service.dart';
import 'package:ortam_app/features/auth/presentation/bootstrap_screen.dart';
import 'package:ortam_app/features/auth/presentation/login_screen.dart';
import 'package:ortam_app/features/auth/presentation/register_screen.dart';
import 'package:ortam_app/features/auth/presentation/welcome_screen.dart';
import 'package:ortam_app/features/auth/presentation/email_verification_screen.dart';
import 'package:ortam_app/features/auth/presentation/update_password_screen.dart';
import 'package:ortam_app/features/auth/presentation/account_restricted_screen.dart';
import 'package:ortam_app/features/auth/presentation/legal_document_screen.dart';
import 'package:ortam_app/features/auth/presentation/identity_completion_screen.dart';
import 'package:ortam_app/features/auth/presentation/account_sessions_screen.dart';
import 'package:ortam_app/features/chat/presentation/chat_room_screen.dart';
import 'package:ortam_app/features/chat/presentation/chat_screen.dart';
import 'package:ortam_app/features/calls/domain/call_models.dart';
import 'package:ortam_app/features/calls/presentation/call_screen.dart';
import 'package:ortam_app/features/community/presentation/open_community_screen.dart';
import 'package:ortam_app/features/discovery/presentation/duo_mode_screen.dart';
import 'package:ortam_app/features/discovery/presentation/single_mode_screen.dart';
import 'package:ortam_app/features/events/presentation/city_events_screen.dart';
import 'package:ortam_app/features/friends/presentation/friend_invite_screen.dart';
import 'package:ortam_app/features/friends/presentation/friends_screen.dart';
import 'package:ortam_app/features/invitations/presentation/duo_invite_screen.dart';
import 'package:ortam_app/features/home/presentation/home_screen.dart';
import 'package:ortam_app/features/home/presentation/main_shell.dart';
import 'package:ortam_app/features/neighborhood/presentation/all_plans_screen.dart';
import 'package:ortam_app/features/neighborhood/presentation/create_plan_screen.dart';
import 'package:ortam_app/features/neighborhood/presentation/neighborhood_detail_screen.dart';
import 'package:ortam_app/features/neighborhood/presentation/neighborhood_screen.dart';
import 'package:ortam_app/features/neighborhood/presentation/plan_detail_screen.dart';
import 'package:ortam_app/features/onboarding/presentation/onboarding_screen.dart';
import 'package:ortam_app/features/notifications/presentation/notifications_screen.dart';
import 'package:ortam_app/features/profile/presentation/account_data_screen.dart';
import 'package:ortam_app/features/profile/presentation/blocked_users_screen.dart';
import 'package:ortam_app/features/profile/presentation/edit_profile_screen.dart';
import 'package:ortam_app/features/profile/presentation/preferences_screen.dart';
import 'package:ortam_app/features/profile/presentation/privacy_screen.dart';
import 'package:ortam_app/features/plus/presentation/plus_screen.dart';
import 'package:ortam_app/features/profile/presentation/profile_screen.dart';
import 'package:ortam_app/features/profile/presentation/public_profile_screen.dart';
import 'package:ortam_app/features/profile/presentation/safety_screen.dart';
import 'package:ortam_app/features/profile/presentation/support_screen.dart';
import 'package:ortam_app/features/profile/presentation/verification_screen.dart';
import 'package:ortam_app/features/profile/presentation/reports_screen.dart';
import 'package:ortam_app/features/university/presentation/campus_detail_screen.dart';
import 'package:ortam_app/features/university/presentation/post_comments_screen.dart';
import 'package:ortam_app/features/university/presentation/university_screen.dart';

final appRootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');

GoRouter createAppRouter() {
  final rootNavigatorKey = appRootNavigatorKey;
  final homeNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'home');
  final neighborhoodNavigatorKey =
      GlobalKey<NavigatorState>(debugLabel: 'neighborhood');
  final chatNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'chat');
  final profileNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'profile');

  return GoRouter(
    navigatorKey: rootNavigatorKey,
    observers: FirebaseObservabilityService.navigatorObservers,
    initialLocation: AppRoutes.bootstrap,
    errorBuilder: (context, state) => const AppErrorScreen(),
    routes: [
      GoRoute(
        path: AppRoutes.bootstrap,
        builder: (context, state) => const BootstrapScreen(),
      ),
      GoRoute(
        path: AppRoutes.welcome,
        builder: (context, state) => const WelcomeScreen(),
      ),
      GoRoute(
        path: AppRoutes.login,
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: AppRoutes.register,
        builder: (context, state) => const RegisterScreen(),
      ),
      GoRoute(
        path: AppRoutes.onboarding,
        builder: (context, state) => const OnboardingScreen(),
      ),
      GoRoute(
        path: AppRoutes.emailVerification,
        builder: (context, state) => EmailVerificationScreen(
          email: state.uri.queryParameters['email'],
        ),
      ),
      GoRoute(
        path: AppRoutes.identityCompletion,
        builder: (context, state) => const IdentityCompletionScreen(),
      ),
      GoRoute(
        path: AppRoutes.updatePassword,
        builder: (context, state) => const UpdatePasswordScreen(),
      ),
      GoRoute(
        path: AppRoutes.accountRestricted,
        builder: (context, state) => const AccountRestrictedScreen(),
      ),
      GoRoute(
        path: AppRoutes.accountSessions,
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => const AccountSessionsScreen(),
      ),
      GoRoute(
        path: AppRoutes.verification,
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => const VerificationScreen(),
      ),
      GoRoute(
        path: AppRoutes.reports,
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => const ReportsScreen(),
      ),
      GoRoute(
        path: AppRoutes.terms,
        builder: (context, state) => const LegalDocumentScreen(type: 'terms'),
      ),
      GoRoute(
        path: AppRoutes.privacyPolicy,
        builder: (context, state) => const LegalDocumentScreen(type: 'privacy'),
      ),
      GoRoute(
        path: AppRoutes.notifications,
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => const NotificationsScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) => MainShell(
          navigationShell: navigationShell,
        ),
        branches: [
          StatefulShellBranch(
            navigatorKey: homeNavigatorKey,
            routes: [
              GoRoute(
                path: AppRoutes.home,
                pageBuilder: (context, state) => const NoTransitionPage(
                  child: HomeScreen(),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            navigatorKey: neighborhoodNavigatorKey,
            routes: [
              GoRoute(
                path: AppRoutes.neighborhood,
                pageBuilder: (context, state) => const NoTransitionPage(
                  child: NeighborhoodScreen(),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            navigatorKey: chatNavigatorKey,
            routes: [
              GoRoute(
                path: AppRoutes.chat,
                pageBuilder: (context, state) => const NoTransitionPage(
                  child: ChatScreen(),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            navigatorKey: profileNavigatorKey,
            routes: [
              GoRoute(
                path: AppRoutes.profile,
                pageBuilder: (context, state) => const NoTransitionPage(
                  child: ProfileScreen(),
                ),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: AppRoutes.single,
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => const SingleModeScreen(),
      ),
      GoRoute(
        path: AppRoutes.duo,
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => RemoteFeatureGate(
          enabled: () => AppFeatureFlags.duo,
          featureName: 'Duo',
          child: const DuoModeScreen(),
        ),
      ),
      GoRoute(
        path: AppRoutes.university,
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => const UniversityScreen(),
      ),
      GoRoute(
        path: AppRoutes.neighborhoodDetail,
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => NeighborhoodDetailScreen(
          neighborhoodId: state.pathParameters['id'] ?? 'konyaalti',
        ),
      ),
      GoRoute(
        path: AppRoutes.createPlan,
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => CreatePlanScreen(
          initialNeighborhoodId: state.uri.queryParameters['neighborhood'],
        ),
      ),
      GoRoute(
        path: AppRoutes.allPlans,
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => const AllPlansScreen(),
      ),
      GoRoute(
        path: AppRoutes.planDetail,
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => PlanDetailScreen(
          planId: state.pathParameters['id'] ?? 'coffee_walk',
        ),
      ),
      GoRoute(
        path: AppRoutes.campusDetail,
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => CampusDetailScreen(
          universityId: state.pathParameters['id'] ?? 'akdeniz',
        ),
      ),
      GoRoute(
        path: AppRoutes.chatRoom,
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => ChatRoomScreen(
          roomId: state.pathParameters['id'] ?? 'lara',
        ),
      ),
      GoRoute(
        path: AppRoutes.call,
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => RemoteFeatureGate(
          enabled: () => AppFeatureFlags.calls,
          featureName: 'ORTAM Arama',
          child: CallScreen(
            roomId: state.pathParameters['roomId'] ?? '',
            peerName: state.uri.queryParameters['name'] ?? 'Kullanıcı',
            type: state.uri.queryParameters['type'] == 'video'
                ? OrtamCallType.video
                : OrtamCallType.audio,
            incomingCallId: state.uri.queryParameters['callId'],
            isIncoming: state.uri.queryParameters['incoming'] == 'true',
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.campusPostComments,
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => PostCommentsScreen(
          postId: state.pathParameters['id'] ?? '',
        ),
      ),
      GoRoute(
        path: AppRoutes.friends,
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => const FriendsScreen(),
      ),
      GoRoute(
        path: AppRoutes.friendInvite,
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => FriendInviteScreen(
          code: state.pathParameters['code'] ?? '',
          inviterName: state.uri.queryParameters['inviter'] ?? '',
        ),
      ),
      GoRoute(
        path: AppRoutes.duoInvite,
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => DuoInviteScreen(
          code: state.pathParameters['code'] ?? '',
          inviterName: state.uri.queryParameters['inviter'] ?? '',
        ),
      ),
      GoRoute(
        path: AppRoutes.userProfile,
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => PublicProfileScreen(
          userId: state.pathParameters['id'] ?? '',
          fallbackName: state.uri.queryParameters['name'],
        ),
      ),
      GoRoute(
        path: AppRoutes.cityEvents,
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => RemoteFeatureGate(
          enabled: () => AppFeatureFlags.cityEvents,
          featureName: 'Şehir etkinlikleri',
          child: const CityEventsScreen(),
        ),
      ),
      GoRoute(
        path: AppRoutes.openCommunity,
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => const OpenCommunityScreen(),
      ),
      GoRoute(
        path: AppRoutes.plus,
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => const PlusScreen(),
      ),
      GoRoute(
        path: AppRoutes.editProfile,
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => const EditProfileScreen(),
      ),
      GoRoute(
        path: AppRoutes.preferences,
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => const PreferencesScreen(),
      ),
      GoRoute(
        path: AppRoutes.privacy,
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => const PrivacyScreen(),
      ),
      GoRoute(
        path: AppRoutes.safety,
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => const SafetyScreen(),
      ),
      GoRoute(
        path: AppRoutes.blockedUsers,
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => const BlockedUsersScreen(),
      ),
      GoRoute(
        path: AppRoutes.accountData,
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => const AccountDataScreen(),
      ),
      GoRoute(
        path: AppRoutes.support,
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => const SupportScreen(),
      ),
    ],
  );
}
