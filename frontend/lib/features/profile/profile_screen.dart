import 'package:flutter/material.dart';
import '../../shared/widgets/pk_modal.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../app/theme.dart';
import '../../services/api_client.dart';
import '../../services/local_cache.dart';
import '../../app/router.dart' show clearOnboardingStatus;
import '../../shared/widgets/pk_animations.dart';
import '../../shared/widgets/pk_button.dart';
import '../../shared/widgets/pk_card.dart';
import '../../shared/widgets/pk_floating_nav.dart';
import '../../shared/widgets/pk_state_views.dart';
import 'linkedin_connect_helper.dart';
import 'tiktok_connect_helper.dart';
import 'x_share_helper.dart';
import 'meta_connect_helper.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _api = ApiClient();
  List<Map<String, dynamic>> _accounts = [];
  Map<String, dynamic>? _quota;
  bool _loading = true;
  Object? _error;

  IconData _platformIcon(String platform) => switch (platform.toLowerCase()) {
    'instagram' => Icons.camera_alt_rounded,
    'facebook' => Icons.facebook_rounded,
    'tiktok' => Icons.music_note_rounded,
    'x' || 'twitter' => Icons.alternate_email_rounded,
    'linkedin' => Icons.business_center_rounded,
    _ => Icons.link_rounded,
  };

  Color _platformColor(String platform) => switch (platform.toLowerCase()) {
    'instagram' => const Color(0xFFE1306C),
    'facebook' => const Color(0xFF1877F2),
    'linkedin' => const Color(0xFF0A66C2),
    _ => context.pkColors.textPrimary,
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([_api.getAccounts(), _api.getQuota()]);
      if (!mounted) return;
      setState(() {
        _accounts = results[0] as List<Map<String, dynamic>>;
        _quota = results[1] as Map<String, dynamic>;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _showConnectSheet() {
    final platforms = [
      'Instagram',
      'Facebook',
      'LinkedIn',
      'TikTok',
      'X (Twitter)',
    ];
    showPkModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
          PkSpacing.lg,
          PkSpacing.lg,
          PkSpacing.lg,
          PkSpacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Connect account', style: ctx.pkText.headlineSmall),
            const SizedBox(height: PkSpacing.sm),
            ...platforms.map(
              (p) => ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(_platformIcon(p), color: _platformColor(p)),
                title: Text(p, style: ctx.pkText.bodyLarge),
                trailing: Icon(
                  Icons.chevron_right_rounded,
                  color: ctx.pkColors.textSecondary,
                ),
                onTap: () async {
                  Navigator.pop(ctx);
                  if (p == 'Facebook' || p == 'Instagram') {
                    final ok = await connectMetaAccount(context, _api);
                    if (ok) _load();
                  } else if (p == 'LinkedIn') {
                    final ok = await connectLinkedInAccount(context, _api);
                    if (ok) _load();
                  } else if (p == 'TikTok') {
                    final ok = await connectTikTokAccount(context, _api);
                    if (ok) _load();
                  } else {
                    await showXInfoDialog(context);
                  }
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pkColors;
    final user = Supabase.instance.client.auth.currentUser;
    final email = user?.email ?? '';
    final name = (user?.userMetadata?['full_name'] ?? 'Creator').toString();

    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: RefreshIndicator(
        color: c.accent,
        onRefresh: _load,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                PkSpacing.md,
                PkSpacing.sm,
                PkSpacing.md,
                pkNavBarBottomClearance(context),
              ),
              children: [
                // User card
                PkCard(
                  padding: const EdgeInsets.all(PkSpacing.md),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 22,
                        backgroundColor: c.accentMuted,
                        child: Icon(Icons.person_rounded, color: c.accent),
                      ),
                      const SizedBox(width: PkSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.pkText.titleMedium,
                            ),
                            if (email.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                email,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.pkText.bodySmall,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: PkSpacing.sm),

                // Plan & Quota card
                PkCard(
                  padding: const EdgeInsets.all(PkSpacing.md),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Plan & AI Quota',
                              style: context.pkText.titleMedium,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _quota?['is_unlimited'] == true
                                  ? 'Pro Plan • Unlimited AI posts'
                                  : 'Free Plan • ${_quota?['remaining'] ?? 1} of ${_quota?['limit'] ?? 1} AI posts left today',
                              style: context.pkText.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.bolt_rounded, color: c.accent),
                    ],
                  ),
                ),
                const SizedBox(height: PkSpacing.sm),

                // Brand Kit
                PkCard(
                  onTap: () => context.push('/brand'),
                  padding: const EdgeInsets.all(PkSpacing.md),
                  child: Row(
                    children: [
                      Icon(Icons.palette_outlined, color: c.accent),
                      const SizedBox(width: PkSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Brand kit',
                              style: context.pkText.titleMedium,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Logo, colors, font and tone',
                              style: context.pkText.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.chevron_right_rounded, color: c.textSecondary),
                    ],
                  ),
                ),
                const SizedBox(height: PkSpacing.lg),

                // Connected Accounts Header
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Connected accounts',
                      style: context.pkText.headlineSmall,
                    ),
                    TextButton(
                      onPressed: _showConnectSheet,
                      child: const Text('+ Connect'),
                    ),
                  ],
                ),
                const SizedBox(height: PkSpacing.xs),

                if (_loading)
                  const PkListSkeleton(itemCount: 2, itemHeight: 72)
                else if (_error != null)
                  PkErrorView.fromError(_error!, onRetry: _load)
                else if (_accounts.isEmpty)
                  PkEmptyView(
                    icon: Icons.link_off_rounded,
                    title: 'No accounts connected',
                    message:
                        'Link Instagram, Facebook, LinkedIn, TikTok, or X to publish in one click.',
                    actionLabel: 'Connect account',
                    onAction: _showConnectSheet,
                  )
                else
                  ...List.generate(_accounts.length, (i) {
                    final a = _accounts[i];
                    final isExpired =
                        a['is_expired'] == true || a['status'] == 'expired';
                    return PkStaggeredEntrance(
                      delay: Duration(milliseconds: 45 * i),
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: PkSpacing.sm),
                        child: PkCard(
                          padding: const EdgeInsets.symmetric(
                            horizontal: PkSpacing.md,
                            vertical: PkSpacing.sm,
                          ),
                          child: Row(
                            children: [
                              CircleAvatar(
                                backgroundColor: _platformColor(
                                  (a['platform'] ?? '').toString(),
                                ).withValues(alpha: 0.12),
                                child: Icon(
                                  _platformIcon(
                                    (a['platform'] ?? '').toString(),
                                  ),
                                  color: _platformColor(
                                    (a['platform'] ?? '').toString(),
                                  ),
                                ),
                              ),
                              const SizedBox(width: PkSpacing.md),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      (a['account_name'] ?? 'Account')
                                          .toString(),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: context.pkText.titleMedium,
                                    ),
                                    const SizedBox(height: 2),
                                    Row(
                                      children: [
                                        Text(
                                          (a['platform'] ?? '')
                                              .toString()
                                              .toUpperCase(),
                                          style: context.pkText.labelSmall,
                                        ),
                                        if (isExpired) ...[
                                          const SizedBox(width: PkSpacing.xs),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: c.warning.withValues(
                                                alpha: 0.16,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(
                                                    PkRadius.pill,
                                                  ),
                                            ),
                                            child: Text(
                                              'Expired',
                                              style: context.pkText.labelSmall
                                                  ?.copyWith(color: c.warning),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              if (isExpired)
                                TextButton(
                                  onPressed: _showConnectSheet,
                                  child: const Text('Reconnect'),
                                )
                              else
                                TextButton(
                                  onPressed: () async {
                                    await _api.disconnectAccount(
                                      a['id'] as int,
                                    );
                                    _load();
                                  },
                                  child: Text(
                                    'Disconnect',
                                    style: TextStyle(color: c.danger),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),

                const SizedBox(height: PkSpacing.lg),

                PkOutlinedButton(
                  label: 'Sign out',
                  onPressed: () async {
                    final userId =
                        Supabase.instance.client.auth.currentUser?.id;
                    if (userId != null) {
                      await LocalCache.clearUser(userId);
                      clearOnboardingStatus(userId);
                    }
                    await Supabase.instance.client.auth.signOut();
                    if (context.mounted) context.go('/login');
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
