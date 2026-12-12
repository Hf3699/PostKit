import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/router.dart';
import '../../app/theme.dart';
import '../../services/api_client.dart';
import '../../shared/widgets/pk_animations.dart';
import '../../shared/widgets/pk_button.dart';
import '../../shared/widgets/pk_card.dart';
import '../../shared/widgets/pk_state_views.dart';

class InboxScreen extends ConsumerStatefulWidget {
  const InboxScreen({super.key});

  @override
  ConsumerState<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends ConsumerState<InboxScreen> {
  final _api = ApiClient();
  List<Map<String, dynamic>> _comments = [];
  bool _autoReply = false;
  bool _loading = true;
  Object? _error;
  int? _replyingId;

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
      final data = await _api.getInbox();
      if (!mounted) return;
      final comments = List<Map<String, dynamic>>.from(data['comments'] ?? []);
      final unread = (data['unread_count'] ?? 0) as int;
      ref.read(unreadInboxCountProvider.notifier).setCount(unread);
      setState(() {
        _comments = comments;
        _autoReply = data['auto_reply_enabled'] == true;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _approveReply(Map<String, dynamic> c) async {
    final id = c['id'] as int;
    if (_replyingId != null) return;
    setState(() => _replyingId = id);
    try {
      String reply = (c['suggested_reply'] ?? '').toString();
      if (reply.isEmpty) {
        reply = await _api.suggestReply(id);
      }
      await _api.sendReply(id, reply);
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not send reply: $e')));
      }
    } finally {
      if (mounted) setState(() => _replyingId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pkColors;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Comments'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: PkSpacing.sm),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Auto-reply', style: context.pkText.bodySmall),
                const SizedBox(width: PkSpacing.xxs),
                Switch(
                  value: _autoReply,
                  onChanged: (v) async {
                    setState(() => _autoReply = v);
                    try {
                      await _api.toggleAutoReply(v);
                    } catch (_) {
                      if (mounted) setState(() => _autoReply = !v);
                    }
                  },
                ),
              ],
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: _buildBody(context, c),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, PostKitColors c) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(PkSpacing.md),
        child: PkListSkeleton(itemCount: 4, itemHeight: 120),
      );
    }

    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(PkSpacing.md),
        child: PkErrorView.fromError(_error!, onRetry: _load),
      );
    }

    if (_comments.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(PkSpacing.md),
        child: PkEmptyView(
          icon: Icons.chat_bubble_outline_rounded,
          title: 'No comments yet',
          message: "Comments from your published posts will appear here.",
        ),
      );
    }

    return RefreshIndicator(
      color: c.accent,
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.all(PkSpacing.md),
        itemCount: _comments.length,
        itemBuilder: (_, i) {
          final item = _comments[i];
          final id = item['id'] as int;
          final replied = item['replied'] == true;
          final suggestion = (item['suggested_reply'] ?? '').toString();

          return PkStaggeredEntrance(
            delay: Duration(milliseconds: 45 * (i % 6)),
            child: Padding(
              padding: const EdgeInsets.only(bottom: PkSpacing.sm),
              child: PkCard(
                padding: const EdgeInsets.all(PkSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            (item['author_name'] ??
                                    item['author_handle'] ??
                                    'User')
                                .toString(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.pkText.titleMedium,
                          ),
                        ),
                        const SizedBox(width: PkSpacing.xs),
                        Text(
                          (item['platform'] ?? '').toString().toUpperCase(),
                          style: context.pkText.labelSmall,
                        ),
                      ],
                    ),
                    const SizedBox(height: PkSpacing.xs),
                    Text(
                      (item['message'] ?? '').toString(),
                      style: context.pkText.bodyMedium,
                    ),
                    const SizedBox(height: PkSpacing.sm),
                    if (replied)
                      Text(
                        'Replied: ${item['reply_text'] ?? ''}',
                        style: context.pkText.bodySmall?.copyWith(
                          color: c.success,
                        ),
                      )
                    else ...[
                      if (suggestion.isNotEmpty) ...[
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(PkSpacing.sm),
                          decoration: BoxDecoration(
                            color: c.surfaceRaised,
                            borderRadius: BorderRadius.circular(PkRadius.card),
                          ),
                          child: Text(
                            'AI suggestion: $suggestion',
                            style: context.pkText.bodySmall,
                          ),
                        ),
                        const SizedBox(height: PkSpacing.sm),
                      ],
                      Align(
                        alignment: Alignment.centerRight,
                        child: PkPrimaryButton(
                          label: suggestion.isEmpty
                              ? 'Suggest & reply'
                              : 'Approve & send',
                          expand: false,
                          loading: _replyingId == id,
                          onPressed: () => _approveReply(item),
                        ),
                      ),
                    ],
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
