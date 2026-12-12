import 'dart:convert';
import 'package:flutter/material.dart';
import '../../app/theme.dart';
import '../../services/api_client.dart';
import '../../shared/widgets/pk_animations.dart';
import '../../shared/widgets/pk_card.dart';
import '../../shared/widgets/pk_state_views.dart';

class PostsScreen extends StatefulWidget {
  const PostsScreen({super.key});

  @override
  State<PostsScreen> createState() => _PostsScreenState();
}

class _PostsScreenState extends State<PostsScreen> {
  final _api = ApiClient();
  String _filter = 'scheduled';
  List<Map<String, dynamic>> _posts = [];
  bool _loading = true;
  Object? _error;

  static const _filters = [
    {'id': 'scheduled', 'label': 'Scheduled'},
    {'id': 'published', 'label': 'Published'},
    {'id': 'draft', 'label': 'Drafts'},
  ];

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
      final list = await _api.getPosts(status: _filter, limit: 50);
      if (mounted) setState(() => _posts = list);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pkColors;

    return Scaffold(
      appBar: AppBar(title: const Text('Posts')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Column(
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: PkSpacing.md,
                    vertical: PkSpacing.xs,
                  ),
                  child: Row(
                    children: _filters.map((f) {
                      final selected = _filter == f['id'];
                      return Padding(
                        padding: const EdgeInsets.only(right: PkSpacing.xs),
                        child: ChoiceChip(
                          label: Text(f['label']!),
                          selected: selected,
                          onSelected: (_) {
                            setState(() => _filter = f['id']!);
                            _load();
                          },
                        ),
                      );
                    }).toList(),
                  ),
                ),
                Expanded(child: _buildList(context, c)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildList(BuildContext context, PostKitColors c) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(PkSpacing.md),
        child: PkListSkeleton(itemCount: 4, itemHeight: 88),
      );
    }

    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(PkSpacing.md),
        child: PkErrorView.fromError(_error!, onRetry: _load),
      );
    }

    if (_posts.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(PkSpacing.md),
        child: PkEmptyView(
          icon: Icons.article_outlined,
          title: 'No $_filter posts',
          message: 'Posts you create or schedule will show up here.',
        ),
      );
    }

    return RefreshIndicator(
      color: c.accent,
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.all(PkSpacing.md),
        itemCount: _posts.length,
        itemBuilder: (_, i) {
          final p = _posts[i];
          return PkStaggeredEntrance(
            delay: Duration(milliseconds: 40 * (i % 6)),
            child: Padding(
              padding: const EdgeInsets.only(bottom: PkSpacing.sm),
              child: PkCard(
                padding: const EdgeInsets.all(PkSpacing.md),
                child: Row(
                  children: [
                    if ((p['image_base64'] ?? '').toString().isNotEmpty ||
                        (p['image_url'] ?? '').toString().isNotEmpty) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(PkRadius.sm),
                        child: (p['image_base64'] ?? '').toString().isNotEmpty
                            ? Image.memory(
                                base64Decode(p['image_base64'].toString()),
                                width: 64,
                                height: 64,
                                fit: BoxFit.cover,
                              )
                            : Image.network(
                                p['image_url'].toString(),
                                width: 64,
                                height: 64,
                                fit: BoxFit.cover,
                              ),
                      ),
                      const SizedBox(width: PkSpacing.md),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            (p['title'] ?? p['brief'] ?? 'Untitled').toString(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.pkText.titleMedium,
                          ),
                          const SizedBox(height: PkSpacing.xxs),
                          Text(
                            (p['caption'] ?? '').toString(),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: context.pkText.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
