import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../features/auth/login_screen.dart';
import '../features/brand/brand_settings_screen.dart';
import '../features/draft/draft_preview_screen.dart';
import '../features/draft/tiktok_composer_screen.dart';
import '../features/home/home_screen.dart';
import '../features/inbox/inbox_screen.dart';
import '../features/onboarding/onboarding_accounts_screen.dart';
import '../features/onboarding/onboarding_brand_screen.dart';
import '../features/posts/posts_screen.dart';
import '../features/posts/post_detail_screen.dart';
import '../features/profile/profile_screen.dart';
import '../models/post.dart';
import '../services/api_client.dart';
import '../services/local_cache.dart';
import '../features/templates/template_editor_screen.dart';
import '../features/templates/templates_screen.dart';
import 'onboarding_redirect.dart';
import '../shared/widgets/pk_animations.dart';
import '../shared/widgets/pk_floating_nav.dart';

/// Shared unread count for the Comments / Inbox badge on Home.
class UnreadInboxNotifier extends Notifier<int> {
  @override
  int build() => 0;
  void setCount(int count) => state = count;
}

final unreadInboxCountProvider = NotifierProvider<UnreadInboxNotifier, int>(
  UnreadInboxNotifier.new,
);

/// Notifies GoRouter whenever Supabase auth state changes.
class _AuthRefreshNotifier extends ChangeNotifier {
  _AuthRefreshNotifier() {
    Supabase.instance.client.auth.onAuthStateChange.listen((_) {
      notifyListeners();
    });
  }
}

final Map<String, bool> _onboardingAllowedByUser = {};

Future<bool> _onboardingAllowed(String userId) async {
  final cached = _onboardingAllowedByUser[userId];
  if (cached != null) return cached;
  final local = await LocalCache.readOnboarding(userId);
  if (local != null) {
    _onboardingAllowedByUser[userId] = local;
    return local;
  }
  try {
    final profile = await ApiClient().getProfile();
    final user = Map<String, dynamic>.from(profile['user'] as Map);
    final allowed =
        user['onboarding_completed'] == true ||
        user['onboarding_skipped'] == true;
    _onboardingAllowedByUser[userId] = allowed;
    await LocalCache.writeOnboarding(userId, allowed);
    return allowed;
  } catch (_) {
    // Unknown server state must not let a new account bypass onboarding.
    return false;
  }
}

void setOnboardingAllowed(String userId, bool allowed) {
  _onboardingAllowedByUser[userId] = allowed;
  LocalCache.writeOnboarding(userId, allowed);
}

void clearOnboardingStatus(String userId) =>
    _onboardingAllowedByUser.remove(userId);

CustomTransitionPage<void> _buildTransitionPage(
  BuildContext context,
  GoRouterState state,
  Widget child,
) {
  final duration = PkMotion.resolve(context, PkMotion.normal);
  return CustomTransitionPage<void>(
    key: state.pageKey,
    transitionDuration: duration,
    reverseTransitionDuration: duration,
    child: child,
    transitionsBuilder: (context, animation, _, child) {
      if (PkMotion.reduceMotion(context)) return child;
      final curved = CurvedAnimation(parent: animation, curve: PkMotion.curve);
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.03),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}

final routerProvider = Provider<GoRouter>((ref) {
  final authRefresh = _AuthRefreshNotifier();
  ref.onDispose(authRefresh.dispose);

  return GoRouter(
    initialLocation: '/',
    refreshListenable: authRefresh,
    redirect: (context, state) async {
      final session = Supabase.instance.client.auth.currentSession;
      final isLoggedIn = session != null;
      final loc = state.matchedLocation;
      if (!isLoggedIn) {
        return onboardingRedirect(
          loggedIn: false,
          onboardingAllowed: false,
          location: loc,
        );
      }
      final allowed = await _onboardingAllowed(session.user.id);
      return onboardingRedirect(
        loggedIn: true,
        onboardingAllowed: allowed,
        location: loc,
      );
    },
    routes: [
      // ─── Auth & Onboarding ────────────────────────
      GoRoute(
        path: '/login',
        pageBuilder: (c, s) => _buildTransitionPage(c, s, const LoginScreen()),
      ),
      GoRoute(
        path: '/login-callback',
        pageBuilder: (c, s) => _buildTransitionPage(
          c,
          s,
          const Scaffold(body: Center(child: CircularProgressIndicator())),
        ),
      ),
      GoRoute(
        path: '/onboarding/accounts',
        pageBuilder: (c, s) =>
            _buildTransitionPage(c, s, const OnboardingAccountsScreen()),
      ),
      GoRoute(
        path: '/onboarding/brand',
        pageBuilder: (c, s) =>
            _buildTransitionPage(c, s, const OnboardingBrandScreen()),
      ),

      // ─── Full-screen flows (no floating nav) ──────
      GoRoute(
        path: '/draft-preview',
        pageBuilder: (c, s) {
          final extra = s.extra as Map<String, dynamic>? ?? {};
          return _buildTransitionPage(
            c,
            s,
            DraftPreviewScreen(initialDraft: extra),
          );
        },
      ),
      GoRoute(
        path: '/tiktok-compose',
        pageBuilder: (c, s) {
          final extra = s.extra as Map<String, dynamic>;
          return _buildTransitionPage(
            c,
            s,
            TikTokComposerScreen(
              accountId: extra['accountId'] as int,
              accountName: (extra['accountName'] ?? 'TikTok').toString(),
              caption: (extra['caption'] ?? '').toString(),
              imageBytes: extra['imageBytes'] as Uint8List,
            ),
          );
        },
      ),
      GoRoute(
        path: '/posts',
        pageBuilder: (c, s) => _buildTransitionPage(c, s, const PostsScreen()),
      ),
      GoRoute(
        path: '/post-detail',
        pageBuilder: (c, s) {
          final post = s.extra as Post;
          return _buildTransitionPage(c, s, PostDetailScreen(post: post));
        },
      ),
      GoRoute(
        path: '/inbox',
        pageBuilder: (c, s) => _buildTransitionPage(c, s, const InboxScreen()),
      ),
      GoRoute(
        path: '/templates/edit',
        pageBuilder: (c, s) {
          final extra = s.extra as Map<String, dynamic>?;
          return _buildTransitionPage(
            c,
            s,
            TemplateEditorScreen(template: extra),
          );
        },
      ),
      GoRoute(
        path: '/brand',
        pageBuilder: (c, s) =>
            _buildTransitionPage(c, s, const BrandSettingsScreen()),
      ),

      // ─── Main 3-Tab Floating Shell ────────────────
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) => AppShell(
          navigationShell: navigationShell,
          hideNavigation: state.matchedLocation.startsWith('/templates/edit'),
        ),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/',
                pageBuilder: (c, s) =>
                    _buildTransitionPage(c, s, const HomeScreen()),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/design',
                pageBuilder: (c, s) =>
                    _buildTransitionPage(c, s, const TemplatesScreen()),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/profile',
                pageBuilder: (c, s) =>
                    _buildTransitionPage(c, s, const ProfileScreen()),
              ),
            ],
          ),
        ],
      ),
    ],
  );
});

/// 3-Tab floating pill navigation shell (Home, Design, Profile).
class AppShell extends StatelessWidget {
  final StatefulNavigationShell navigationShell;
  final bool hideNavigation;
  const AppShell({
    super.key,
    required this.navigationShell,
    this.hideNavigation = false,
  });

  static const _items = [
    PkNavItem(
      label: 'Home',
      icon: Icons.home_outlined,
      activeIcon: Icons.home_rounded,
    ),
    PkNavItem(
      label: 'Design',
      icon: Icons.layers_outlined,
      activeIcon: Icons.layers_rounded,
    ),
    PkNavItem(
      label: 'Profile',
      icon: Icons.person_outline_rounded,
      activeIcon: Icons.person_rounded,
    ),
  ];

  int _currentIndex(BuildContext context) {
    return navigationShell.currentIndex;
  }

  @override
  Widget build(BuildContext context) {
    final idx = _currentIndex(context);
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final routeCovered = !(ModalRoute.of(context)?.isCurrent ?? true);
    final showNavigation = !hideNavigation && !keyboardOpen && !routeCovered;
    return Scaffold(
      extendBody: showNavigation,
      body: AnimatedSwitcher(
        duration: PkMotion.resolve(context, PkMotion.fast),
        child: navigationShell,
      ),
      bottomNavigationBar: showNavigation
          ? PkFloatingNavBar(
              currentIndex: idx,
              items: _items,
              onTap: (index) {
                switch (index) {
                  case 0:
                    navigationShell.goBranch(0);
                  case 1:
                    navigationShell.goBranch(1);
                  case 2:
                    navigationShell.goBranch(2);
                }
              },
            )
          : null,
    );
  }
}
