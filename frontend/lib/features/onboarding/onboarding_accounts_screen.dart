import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../app/theme.dart';
import '../../services/api_client.dart';
import '../profile/linkedin_connect_helper.dart';
import '../profile/meta_connect_helper.dart';
import '../profile/tiktok_connect_helper.dart';
import '../profile/x_share_helper.dart';
import '../../shared/widgets/pk_button.dart';
import '../../shared/widgets/pk_card.dart';

class OnboardingAccountsScreen extends StatefulWidget {
  const OnboardingAccountsScreen({super.key});

  @override
  State<OnboardingAccountsScreen> createState() =>
      _OnboardingAccountsScreenState();
}

class _OnboardingAccountsScreenState extends State<OnboardingAccountsScreen> {
  final _api = ApiClient();
  final Set<String> _connected = {};

  static const _platforms = [
    {'id': 'instagram', 'name': 'Instagram', 'icon': Icons.camera_alt_rounded},
    {'id': 'facebook', 'name': 'Facebook', 'icon': Icons.facebook_rounded},
    {
      'id': 'linkedin',
      'name': 'LinkedIn',
      'icon': Icons.business_center_rounded,
    },
    {'id': 'tiktok', 'name': 'TikTok', 'icon': Icons.music_note_rounded},
    {
      'id': 'twitter',
      'name': 'X (Twitter)',
      'icon': Icons.alternate_email_rounded,
    },
  ];

  Future<void> _connect(String platform) async {
    try {
      if (platform == 'facebook' || platform == 'instagram') {
        final ok = await connectMetaAccount(context, _api);
        if (ok && mounted) setState(() => _connected.add(platform));
        return;
      } else if (platform == 'linkedin') {
        final ok = await connectLinkedInAccount(context, _api);
        if (ok && mounted) setState(() => _connected.add(platform));
        return;
      } else if (platform == 'tiktok') {
        final ok = await connectTikTokAccount(context, _api);
        if (ok && mounted) setState(() => _connected.add(platform));
        return;
      } else if (platform == 'twitter') {
        // X has no connection: it is a manual share. Never mark it connected.
        await showXInfoDialog(context);
        return;
      }
      if (mounted) setState(() => _connected.add(platform));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Configure OAuth keys in backend .env to link $platform.',
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pkColors;

    return Scaffold(
      appBar: AppBar(
        actions: [
          TextButton(
            onPressed: () => context.go('/onboarding/brand'),
            child: Text(
              'Skip for now',
              style: TextStyle(color: c.textSecondary),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 540),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: PkSpacing.lg,
                vertical: PkSpacing.sm,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Connect accounts', style: context.pkText.headlineLarge),
                  const SizedBox(height: PkSpacing.xs),
                  Text(
                    'Pick at least one platform to publish to.',
                    style: context.pkText.bodyMedium?.copyWith(
                      color: c.textSecondary,
                    ),
                  ),
                  const SizedBox(height: PkSpacing.lg),
                  Expanded(
                    child: ListView.separated(
                      itemCount: _platforms.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: PkSpacing.sm),
                      itemBuilder: (_, i) {
                        final p = _platforms[i];
                        final id = p['id'] as String;
                        final isDone = _connected.contains(id);

                        return PkCard(
                          padding: const EdgeInsets.symmetric(
                            horizontal: PkSpacing.md,
                            vertical: PkSpacing.sm,
                          ),
                          child: Row(
                            children: [
                              CircleAvatar(
                                backgroundColor: c.surfaceRaised,
                                child: Icon(
                                  p['icon'] as IconData,
                                  color: c.textPrimary,
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: PkSpacing.md),
                              Expanded(
                                child: Text(
                                  p['name'] as String,
                                  style: context.pkText.titleMedium,
                                ),
                              ),
                              if (isDone)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: PkSpacing.sm,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: c.accentMuted,
                                    borderRadius: BorderRadius.circular(
                                      PkRadius.pill,
                                    ),
                                  ),
                                  child: Text(
                                    'Connected',
                                    style: context.pkText.labelSmall?.copyWith(
                                      color: c.accent,
                                    ),
                                  ),
                                )
                              else
                                TextButton(
                                  onPressed: () => _connect(id),
                                  child: Text(id == 'twitter' ? 'How it works' : 'Connect'),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: PkSpacing.md),
                  PkPrimaryButton(
                    label: 'Continue',
                    onPressed: () => context.go('/onboarding/brand'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
