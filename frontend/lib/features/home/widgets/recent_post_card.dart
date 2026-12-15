import 'dart:convert';
import '../../../shared/widgets/pk_modal.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme.dart';
import '../../../models/post.dart';
import '../../../shared/widgets/pk_animations.dart';
import '../../../shared/widgets/pk_card.dart';

class RecentPostCard extends StatefulWidget {
  final Post post;
  final int index;
  final VoidCallback? onRetryMetrics;

  const RecentPostCard({
    super.key,
    required this.post,
    this.index = 0,
    this.onRetryMetrics,
  });

  @override
  State<RecentPostCard> createState() => _RecentPostCardState();
}

class _RecentPostCardState extends State<RecentPostCard> {
  bool _pressed = false;

  IconData _platformIcon(String platform) {
    switch (platform) {
      case 'instagram':
        return Icons.camera_alt_outlined;
      case 'facebook':
        return Icons.facebook_rounded;
      case 'linkedin':
        return Icons.business_center_rounded;
      case 'tiktok':
        return Icons.music_note_rounded;
      case 'twitter':
        return Icons.alternate_email_rounded;
      default:
        return Icons.public_rounded;
    }
  }

  (String label, Color color) _statusStyle(PostKitColors c) {
    switch (widget.post.status) {
      case 'published':
        return ('Published', c.success);
      case 'scheduled':
        return ('Scheduled', c.warning);
      case 'failed':
        return ('Failed', c.danger);
      case 'partial':
        return ('Partial', c.warning);
      default:
        return ('Draft', c.textSecondary);
    }
  }

  void _showLikesBreakdown(BuildContext context) {
    final c = context.pkColors;
    final likes = widget.post.likesByPlatform;
    final errors = widget.post.likesErrors;

    showPkModalBottomSheet(
      context: context,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(PkRadius.sheet),
        ),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(PkSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.favorite_rounded, color: c.danger, size: 20),
                  const SizedBox(width: PkSpacing.xs),
                  Text(
                    'Likes (${formatCompactCount(widget.post.totalLikes)})',
                    style: context.pkText.titleLarge,
                  ),
                ],
              ),
              const SizedBox(height: PkSpacing.md),
              if (likes.isEmpty && errors.isEmpty)
                Text(
                  'Likes have not synced yet.',
                  style: context.pkText.bodyMedium?.copyWith(
                    color: c.textSecondary,
                  ),
                )
              else ...[
                ...likes.entries.map(
                  (e) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(_platformIcon(e.key), color: c.accent),
                    title: Text(e.key[0].toUpperCase() + e.key.substring(1)),
                    trailing: Text(
                      formatCompactCount(e.value),
                      style: context.pkText.titleSmall,
                    ),
                  ),
                ),
                ...errors.entries.map(
                  (e) => Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Row(
                      children: [
                        Icon(
                          Icons.warning_amber_rounded,
                          size: 16,
                          color: c.warning,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            '${e.key[0].toUpperCase()}${e.key.substring(1)}: ${e.value}',
                            style: context.pkText.bodySmall?.copyWith(
                              color: c.warning,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pkColors;
    final post = widget.post;
    final (statusLabel, statusColor) = _statusStyle(c);
    final dateText = formatPostDate(
      post.status == 'scheduled'
          ? post.scheduledAt
          : (post.publishedAt ?? post.createdAt),
    );
    final reduceMotion = PkMotion.reduceMotion(context);
    final hasBase64 = post.imageBase64 != null && post.imageBase64!.isNotEmpty;
    final hasUrl = post.imageUrl != null && post.imageUrl!.isNotEmpty;
    final hasImage = hasBase64 || hasUrl;

    Widget buildThumb() {
      if (hasBase64) {
        return Image.memory(
          base64Decode(post.imageBase64!),
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => Container(
            color: c.surfaceRaised,
            alignment: Alignment.center,
            child: Icon(
              Icons.broken_image_outlined,
              color: c.textSecondary,
              size: 28,
            ),
          ),
        );
      }
      return Image.network(
        post.imageUrl!,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => Container(
          color: c.surfaceRaised,
          alignment: Alignment.center,
          padding: const EdgeInsets.all(PkSpacing.xs),
          child: Icon(
            Icons.broken_image_outlined,
            color: c.textSecondary,
            size: 28,
          ),
        ),
      );
    }

    final card = AnimatedScale(
      scale: (_pressed && !reduceMotion) ? 0.98 : 1.0,
      duration: PkMotion.resolve(context, PkMotion.fast),
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapCancel: () => setState(() => _pressed = false),
        onTapUp: (_) => setState(() => _pressed = false),
        onTap: () => context.push('/post-detail', extra: post),
        child: Padding(
          padding: const EdgeInsets.only(bottom: PkSpacing.sm),
          child: PkCard(
            padding: const EdgeInsets.all(PkSpacing.sm),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // ─── LEFT COLUMN: Image (37% width) or Caption fallback ───
                  Expanded(
                    flex: 37,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: hasImage
                          ? Hero(
                              tag: 'post_hero_${post.id}',
                              child: buildThumb(),
                            )
                          : Container(
                              color: c.surfaceRaised,
                              padding: const EdgeInsets.all(PkSpacing.xs),
                              alignment: Alignment.topLeft,
                              child: Text(
                                post.caption.isEmpty
                                    ? 'No caption'
                                    : post.caption,
                                maxLines: 5,
                                overflow: TextOverflow.ellipsis,
                                style: context.pkText.bodySmall?.copyWith(
                                  color: c.textPrimary,
                                  height: 1.35,
                                ),
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(width: PkSpacing.sm),

                  // ─── RIGHT COLUMN: Status, 3 Comments, View All, Likes ───
                  Expanded(
                    flex: 63,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        // 1. Status chip + date/scheduled time
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: statusColor.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(
                                  PkRadius.pill,
                                ),
                              ),
                              child: Text(
                                statusLabel,
                                style: context.pkText.labelSmall?.copyWith(
                                  color: statusColor,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                dateText,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.end,
                                style: context.pkText.labelSmall?.copyWith(
                                  color: c.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: PkSpacing.xs),

                        // 2. Latest comments (or scheduled note)
                        if (post.status == 'scheduled')
                          Text(
                            dateText.isEmpty
                                ? 'Scheduled to publish'
                                : 'Scheduled for $dateText',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: context.pkText.bodySmall?.copyWith(
                              color: c.textSecondary,
                            ),
                          )
                        else if (post.latestComments.isEmpty &&
                            post.commentsErrors.isNotEmpty)
                          InkWell(
                            onTap: widget.onRetryMetrics,
                            child: Text(
                              'Sync failed, tap to retry',
                              style: context.pkText.bodySmall?.copyWith(
                                color: c.warning,
                              ),
                            ),
                          )
                        else if (post.latestComments.isEmpty &&
                            post.commentsCountByPlatform.isEmpty)
                          Text(
                            'Comments have not synced yet',
                            style: context.pkText.bodySmall?.copyWith(
                              color: c.textSecondary,
                            ),
                          )
                        else if (post.latestComments.isEmpty)
                          Text(
                            post.commentsCountByPlatform.values.every(
                                  (count) => count == 0,
                                )
                                ? 'No comments yet'
                                : 'No recent comments returned',
                            style: context.pkText.bodySmall?.copyWith(
                              color: c.textSecondary,
                            ),
                          )
                        else
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                post.commentsCountByPlatform.isEmpty
                                    ? 'Latest comments'
                                    : 'Comments (${post.commentsCountByPlatform.values.fold<int>(0, (sum, count) => sum + count)})',
                                style: context.pkText.labelSmall?.copyWith(
                                  color: c.textSecondary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 4),
                              ...post.latestComments.map(
                                (cm) => Padding(
                                  padding: const EdgeInsets.only(bottom: 3),
                                  child: Row(
                                    children: [
                                      CircleAvatar(
                                        radius: 8,
                                        backgroundColor: c.surfaceRaised,
                                        child: Text(
                                          cm.author.characters.first
                                              .toUpperCase(),
                                          style: const TextStyle(fontSize: 9),
                                        ),
                                      ),
                                      const SizedBox(width: 5),
                                      Expanded(
                                        child: Text(
                                          '${cm.author}: ${cm.text}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: context.pkText.bodySmall
                                              ?.copyWith(fontSize: 12),
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Icon(
                                        _platformIcon(cm.platform),
                                        size: 11,
                                        color: c.textSecondary,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        const SizedBox(height: 4),

                        // 3 & 4. View all comments + Total likes with count-up
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            GestureDetector(
                              onTap: () => context.push('/inbox'),
                              child: Text(
                                'View all comments',
                                style: context.pkText.labelSmall?.copyWith(
                                  color: c.accent,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            if (post.status != 'scheduled' &&
                                post.likesByPlatform.isNotEmpty)
                              InkWell(
                                borderRadius: BorderRadius.circular(
                                  PkRadius.pill,
                                ),
                                onTap: () => _showLikesBreakdown(context),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.favorite_rounded,
                                        size: 14,
                                        color: c.danger,
                                      ),
                                      const SizedBox(width: 4),
                                      TweenAnimationBuilder<int>(
                                        tween: IntTween(
                                          begin: 0,
                                          end: post.totalLikes,
                                        ),
                                        duration: PkMotion.resolve(
                                          context,
                                          const Duration(milliseconds: 280),
                                        ),
                                        builder: (_, val, _) => Text(
                                          formatCompactCount(val),
                                          style: context.pkText.labelSmall
                                              ?.copyWith(
                                                fontWeight: FontWeight.w700,
                                              ),
                                        ),
                                      ),
                                      if (post.likesErrors.isNotEmpty) ...[
                                        const SizedBox(width: 3),
                                        Icon(
                                          Icons.warning_amber_rounded,
                                          size: 12,
                                          color: c.warning,
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            if (post.status != 'scheduled' &&
                                post.likesByPlatform.isEmpty &&
                                post.likesErrors.isNotEmpty)
                              InkWell(
                                onTap: widget.onRetryMetrics,
                                child: Text(
                                  'Sync failed, tap to retry',
                                  style: context.pkText.labelSmall?.copyWith(
                                    color: c.warning,
                                  ),
                                ),
                              ),
                            if (post.status != 'scheduled' &&
                                post.likesByPlatform.isEmpty &&
                                post.likesErrors.isEmpty)
                              Text(
                                'Likes —',
                                style: context.pkText.labelSmall?.copyWith(
                                  color: c.textSecondary,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    if (reduceMotion) return card;

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 180 + (widget.index * 45).clamp(0, 160)),
      curve: PkMotion.curve,
      builder: (_, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, 10 * (1 - t)),
          child: child,
        ),
      ),
      child: card,
    );
  }
}
