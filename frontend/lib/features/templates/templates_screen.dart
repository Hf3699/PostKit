import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../app/theme.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../services/api_client.dart';
import '../../services/local_cache.dart';
import '../../shared/widgets/pk_animations.dart';
import '../../shared/widgets/pk_card.dart';
import '../../shared/widgets/pk_floating_nav.dart';
import '../../shared/widgets/pk_state_views.dart';

class TemplatesScreen extends StatefulWidget {
  const TemplatesScreen({super.key});

  @override
  State<TemplatesScreen> createState() => _TemplatesScreenState();
}

class _TemplatesScreenState extends State<TemplatesScreen> {
  final _api = ApiClient();
  List<Map<String, dynamic>> _templates = [];
  final Map<int, Uint8List> _previews = {};
  final Set<int> _failedPreviews = {};
  bool _loading = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    final cached = userId == null
        ? null
        : await LocalCache.readList(userId, 'templates');
    if (!mounted) return;
    setState(() {
      _loading = cached == null;
      _error = null;
      if (cached != null) {
        _templates = cached;
        _setPreviews(cached);
      }
    });
    try {
      final list = await _api.getTemplates();
      if (userId != null) await LocalCache.write(userId, 'templates', list);
      if (!mounted) return;
      setState(() {
        _templates = list;
        _setPreviews(list);
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          if (_templates.isEmpty) _error = e;
          _loading = false;
        });
      }
    }
  }

  void _setPreviews(List<Map<String, dynamic>> templates) {
    _previews.clear();
    _failedPreviews.clear();
    for (final template in templates) {
      final id = template['id'] as int?;
      final encoded = template['preview_image'] as String?;
      if (id == null) continue;
      if (encoded == null || encoded.isEmpty) {
        _failedPreviews.add(id);
        continue;
      }
      try {
        _previews[id] = Uint8List.fromList(base64Decode(encoded));
      } on FormatException {
        _failedPreviews.add(id);
      }
    }
  }

  Future<void> _openEditor([Map<String, dynamic>? template]) async {
    await context.push('/templates/edit', extra: template);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pkColors;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Design'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: PkSpacing.xs),
            child: TextButton.icon(
              onPressed: () => _openEditor(),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('New'),
            ),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: _buildBody(context, c),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, PostKitColors c) {
    if (_loading) {
      return Padding(
        padding: EdgeInsets.fromLTRB(
          PkSpacing.md,
          PkSpacing.md,
          PkSpacing.md,
          pkNavBarBottomClearance(context),
        ),
        child: const PkGridSkeleton(itemCount: 4),
      );
    }

    if (_error != null) {
      return Padding(
        padding: EdgeInsets.fromLTRB(
          PkSpacing.md,
          PkSpacing.md,
          PkSpacing.md,
          pkNavBarBottomClearance(context),
        ),
        child: PkErrorView.fromError(_error!, onRetry: _load),
      );
    }

    if (_templates.isEmpty) {
      return Padding(
        padding: EdgeInsets.fromLTRB(
          PkSpacing.md,
          PkSpacing.md,
          PkSpacing.md,
          pkNavBarBottomClearance(context),
        ),
        child: PkEmptyView(
          icon: Icons.layers_outlined,
          title: 'No templates yet',
          message: 'Create a reusable post template for your brand in seconds.',
          actionLabel: 'Create template',
          onAction: () => _openEditor(),
        ),
      );
    }

    return RefreshIndicator(
      color: c.accent,
      onRefresh: () async {
        _previews.clear();
        _failedPreviews.clear();
        await _load();
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          final crossAxisCount = constraints.maxWidth > 540 ? 3 : 2;
          return GridView.builder(
            padding: EdgeInsets.fromLTRB(
              PkSpacing.md,
              PkSpacing.sm,
              PkSpacing.md,
              pkNavBarBottomClearance(context),
            ),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: crossAxisCount,
              crossAxisSpacing: PkSpacing.sm,
              mainAxisSpacing: PkSpacing.sm,
              childAspectRatio: 0.78,
            ),
            itemCount: _templates.length,
            itemBuilder: (_, i) {
              final t = _templates[i];
              final id = t['id'] as int?;
              final preview = id != null ? _previews[id] : null;
              final failed = id != null && _failedPreviews.contains(id);

              return PkStaggeredEntrance(
                delay: Duration(milliseconds: 40 * (i % 6)),
                child: PkCard(
                  onTap: () => _openEditor(t),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: preview != null
                            ? Image.memory(
                                preview,
                                width: double.infinity,
                                cacheWidth: 360,
                                cacheHeight: 460,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) =>
                                    _MissingPreview(c: c),
                              )
                            : failed
                            ? _MissingPreview(c: c)
                            : const PkShimmerBox(
                                height: double.infinity,
                                borderRadius: 0,
                              ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(PkSpacing.sm),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              (t['name'] ?? 'Template').toString(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.pkText.titleMedium,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              (t['base_layout'] ?? 'news')
                                  .toString()
                                  .toUpperCase(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.pkText.labelSmall,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _MissingPreview extends StatelessWidget {
  final PostKitColors c;
  const _MissingPreview({required this.c});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: c.surfaceRaised,
      child: Center(
        child: Icon(Icons.image_outlined, color: c.textSecondary, size: 28),
      ),
    );
  }
}
