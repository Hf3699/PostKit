import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:social_marketing/app/theme.dart';
import 'package:social_marketing/features/auth/login_screen.dart';
import 'package:social_marketing/features/brand/brand_kit_helpers.dart';
import 'package:social_marketing/features/draft/draft_preview_screen.dart';
import 'package:social_marketing/features/home/widgets/recent_post_card.dart';
import 'package:social_marketing/features/onboarding/onboarding_brand_screen.dart';
import 'package:social_marketing/models/post.dart';
import 'package:social_marketing/shared/widgets/pk_floating_nav.dart';
import 'package:social_marketing/shared/widgets/pk_state_views.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  Widget wrapWithTheme(
    Widget child, {
    Size size = const Size(390, 844),
    double textScale = 1.0,
  }) {
    return MediaQuery(
      data: MediaQueryData(
        size: size,
        textScaler: TextScaler.linear(textScale),
      ),
      child: MaterialApp(theme: buildPostKitDarkTheme(), home: child),
    );
  }

  testWidgets('LoginScreen renders PostKit branding and auth controls', (
    tester,
  ) async {
    await tester.pumpWidget(wrapWithTheme(const LoginScreen()));
    await tester.pumpAndSettle();

    expect(find.text('PostKit'), findsOneWidget);
    expect(find.text('Create and post with one click'), findsOneWidget);
    expect(find.text('Email address'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.text('Sign up'), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);
    expect(find.text('Continue with Facebook'), findsOneWidget);
    expect(find.text('Already have an account? Log in'), findsOneWidget);
  });

  testWidgets('LoginScreen validates empty/invalid email and weak password', (
    tester,
  ) async {
    await tester.pumpWidget(wrapWithTheme(const LoginScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Sign up'));
    await tester.pumpAndSettle();
    expect(find.text('Enter your email address.'), findsOneWidget);
    expect(find.text('Enter your password.'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'bad-email');
    await tester.enterText(find.byType(TextField).last, '123');
    await tester.tap(find.text('Sign up'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a valid email address.'), findsOneWidget);
    expect(
      find.text('Password must be at least 6 characters.'),
      findsOneWidget,
    );
  });

  testWidgets('LoginScreen fits small screen and large font without overflow', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrapWithTheme(
        const LoginScreen(),
        size: const Size(320, 568),
        textScale: 1.5,
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('LoginScreen fits large tablet screen without overflow', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrapWithTheme(const LoginScreen(), size: const Size(820, 1180)),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('PkFloatingNavBar switches between Home, Design, Profile', (
    tester,
  ) async {
    int selected = 0;
    await tester.pumpWidget(
      wrapWithTheme(
        StatefulBuilder(
          builder: (context, setState) => Scaffold(
            extendBody: true,
            body: const SizedBox.expand(),
            bottomNavigationBar: PkFloatingNavBar(
              currentIndex: selected,
              onTap: (i) => setState(() => selected = i),
              items: const [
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
              ],
            ),
          ),
        ),
      ),
    );

    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Design'), findsOneWidget);
    expect(find.text('Profile'), findsOneWidget);

    await tester.tap(find.text('Design'));
    await tester.pumpAndSettle();
    expect(selected, 1);

    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    expect(selected, 2);
  });

  testWidgets('PkErrorView detects offline error and triggers retry', (
    tester,
  ) async {
    bool retried = false;
    await tester.pumpWidget(
      wrapWithTheme(
        Scaffold(
          body: PkErrorView.fromError(
            'SocketException: Failed host lookup',
            onRetry: () => retried = true,
          ),
        ),
      ),
    );

    expect(find.text('You appear to be offline'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(retried, isTrue);
  });

  testWidgets(
    'OnboardingBrandScreen fits small and large screens without overflow',
    (tester) async {
      await tester.pumpWidget(
        wrapWithTheme(
          const OnboardingBrandScreen(),
          size: const Size(320, 568),
          textScale: 1.4,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Tell us about your page'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        wrapWithTheme(
          const OnboardingBrandScreen(),
          size: const Size(820, 1180),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'BrandKitHelpers live sample caption & validators work for edge cases',
    () {
      expect(BrandKitHelpers.isValidHex('#6C8EEF'), isTrue);
      expect(BrandKitHelpers.isValidHex('ZZZZZZ'), isFalse);
      expect(BrandKitHelpers.isValidPhone('+92 300 1234567'), isTrue);
      expect(BrandKitHelpers.isValidPhone('abc'), isFalse);

      final shortHype = BrandKitHelpers.buildSampleCaption(
        tones: ['Hype'],
        length: 'Short',
        emojiLevel: 'Lots',
        businessName: 'لاہور ککس 👟',
      );
      expect(shortHype, contains('لاہور ککس 👟'));
      expect(shortHype, contains('🔥'));
    },
  );

  testWidgets(
    'DraftPreviewScreen renders conflict warning and fits small & large screens',
    (tester) async {
      final mockDraft = {
        'case_type': 'B',
        'template': 'news',
        'copy': {
          'title': 'Messi Match',
          'caption': 'Get ready for Messi vs FC Cincinnati on Feb 19!',
        },
        'facts_check': 'conflict',
        'conflict_message':
            'Messi next match is Feb 19. Your text said tomorrow.',
        'user_wording_caption': 'Messi plays tomorrow!',
        'sources': [
          {
            'title': 'Inter Miami CF',
            'url': 'https://www.intermiamicf.com/schedule/matches',
          },
        ],
      };

      await tester.pumpWidget(
        wrapWithTheme(
          DraftPreviewScreen(initialDraft: mockDraft),
          size: const Size(320, 568),
          textScale: 1.3,
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Messi next match is Feb 19. Your text said tomorrow.'),
        findsOneWidget,
      );
      expect(find.text('Use my wording instead'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Use my wording instead'));
      await tester.pumpAndSettle();
      expect(find.text('Messi plays tomorrow!'), findsOneWidget);

      await tester.pumpWidget(
        wrapWithTheme(
          DraftPreviewScreen(initialDraft: mockDraft),
          size: const Size(820, 1180),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'RecentPostCard renders 2-column layout, 1.2K likes & fits small/large screens',
    (tester) async {
      final post = Post(
        id: 42,
        caption: 'نئی کلیکشن آ گئی ہے! 👟🔥',
        status: 'published',
        createdAt: DateTime(2026, 12, 8, 10, 30),
        likesByPlatform: {'instagram': 800, 'facebook': 400},
        latestComments: const [
          PostComment(
            author: 'Ali',
            text: 'Price please?',
            platform: 'instagram',
          ),
          PostComment(
            author: 'Sara',
            text: 'Love these!',
            platform: 'facebook',
          ),
        ],
      );

      await tester.pumpWidget(
        wrapWithTheme(
          Scaffold(body: RecentPostCard(post: post)),
          size: const Size(320, 568),
          textScale: 1.3,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Published'), findsOneWidget);
      expect(find.text('1.2K'), findsOneWidget);
      expect(find.text('View all comments'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        wrapWithTheme(
          Scaffold(body: RecentPostCard(post: post)),
          size: const Size(820, 1180),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}
