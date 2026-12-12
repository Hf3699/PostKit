import 'package:flutter_test/flutter_test.dart';
import 'package:social_marketing/app/onboarding_redirect.dart';

void main() {
  test('signed-out users can only stay on login', () {
    expect(
      onboardingRedirect(
        loggedIn: false,
        onboardingAllowed: false,
        location: '/design',
      ),
      '/login',
    );
    expect(
      onboardingRedirect(
        loggedIn: false,
        onboardingAllowed: false,
        location: '/login',
      ),
      isNull,
    );
  });

  test('new signed-in users are routed through onboarding', () {
    expect(
      onboardingRedirect(
        loggedIn: true,
        onboardingAllowed: false,
        location: '/',
      ),
      '/onboarding/accounts',
    );
    expect(
      onboardingRedirect(
        loggedIn: true,
        onboardingAllowed: false,
        location: '/login-callback',
      ),
      '/onboarding/accounts',
    );
    expect(
      onboardingRedirect(
        loggedIn: true,
        onboardingAllowed: false,
        location: '/onboarding/brand',
      ),
      isNull,
    );
  });

  test('completed and skipped users can reach home', () {
    expect(
      onboardingRedirect(
        loggedIn: true,
        onboardingAllowed: true,
        location: '/onboarding/accounts',
      ),
      '/',
    );
    expect(
      onboardingRedirect(
        loggedIn: true,
        onboardingAllowed: true,
        location: '/login',
      ),
      '/',
    );
    expect(
      onboardingRedirect(
        loggedIn: true,
        onboardingAllowed: true,
        location: '/login-callback',
      ),
      '/',
    );
  });
}
