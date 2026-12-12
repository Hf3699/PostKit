String? onboardingRedirect({
  required bool loggedIn,
  required bool onboardingAllowed,
  required String location,
}) {
  final isLogin = location == '/login';
  final isAuthCallback = location == '/login-callback';
  final isOnboarding = location.startsWith('/onboarding/');
  if (!loggedIn) return isLogin ? null : '/login';
  if (!onboardingAllowed && !isOnboarding) return '/onboarding/accounts';
  if (onboardingAllowed && (isLogin || isAuthCallback || isOnboarding)) {
    return '/';
  }
  return null;
}
