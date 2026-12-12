import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../app/theme.dart';
import '../../models/post.dart';
import '../../shared/widgets/pk_card.dart';
import '../../shared/widgets/pk_floating_nav.dart';

class PostDetailScreen extends StatelessWidget {
  final Post post;
  const PostDetailScreen({super.key, required this.post});

  @override
  Widget build(BuildContext context) {
    final c = context.pkColors;
    final dateText = formatPostDate(
      post.status == 'scheduled'
          ? post.scheduledAt
          : (post.publishedAt ?? post.createdAt),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Post details')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              PkSpacing.md,
              PkSpacing.md,
              PkSpacing.md,
              pkBottomClearance(context),
            ),
            children: [
              if ((post.imageBase64 != null && post.imageBase64!.isNotEmpty) ||
                  (post.imageUrl != null && post.imageUrl!.isNotEmpty)) ...[
                Hero(
                  tag: 'post_hero_${post.id}',
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(PkRadius.card),
                    child:
                        post.imageBase64 != null && post.imageBase64!.isNotEmpty
                        ? Image.memory(
                            base64Decode(post.imageBase64!),
                            fit: BoxFit.cover,
                          )
                        : Image.network(
                            post.imageUrl!,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Container(
                              height: 200,
                              color: c.surfaceRaised,
                              child: Icon(
                                Icons.broken_image_outlined,
                                color: c.textSecondary,
                                size: 36,
                              ),
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: PkSpacing.md),
              ],

              PkCard(
                padding: const EdgeInsets.all(PkSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          post.status.toUpperCase(),
                          style: context.pkText.labelMedium?.copyWith(
                            color: c.accent,
                          ),
                        ),
                        if (dateText.isNotEmpty)
                          Text(
                            dateText,
                            style: context.pkText.bodySmall?.copyWith(
                              color: c.textSecondary,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: PkSpacing.sm),
                    Text(
                      post.caption.isEmpty ? 'No caption' : post.caption,
                      style: context.pkText.bodyLarge,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: PkSpacing.md),

              if (post.status == 'published' || post.status == 'partial') ...[
                PkCard(
                  padding: const EdgeInsets.all(PkSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Likes (${formatCompactCount(post.totalLikes)})',
                        style: context.pkText.titleSmall,
                      ),
                      const SizedBox(height: PkSpacing.xs),
                      ...post.likesByPlatform.entries.map(
                        (e) => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(e.key[0].toUpperCase() + e.key.substring(1)),
                              Text(
                                formatCompactCount(e.value),
                                style: context.pkText.titleSmall,
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (post.likesByPlatform.isEmpty &&
                          post.likesErrors.isNotEmpty)
                        TextButton(
                          onPressed: () => context.go('/'),
                          child: const Text('Sync failed, tap to retry'),
                        )
                      else if (post.likesByPlatform.isEmpty)
                        Text(
                          'Likes —',
                          style: context.pkText.bodySmall?.copyWith(
                            color: c.textSecondary,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: PkSpacing.md),
              ],

              PkCard(
                padding: const EdgeInsets.all(PkSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          post.commentsCountByPlatform.isEmpty
                              ? 'Comments —'
                              : 'Comments (${post.commentsCountByPlatform.values.fold<int>(0, (sum, count) => sum + count)})',
                          style: context.pkText.titleSmall,
                        ),
                        TextButton(
                          onPressed: () => context.push('/inbox'),
                          child: const Text('Open Inbox'),
                        ),
                      ],
                    ),
                    if (post.latestComments.isEmpty &&
                        post.commentsErrors.isNotEmpty)
                      TextButton(
                        onPressed: () => context.go('/'),
                        child: const Text('Sync failed, tap to retry'),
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
                      ...post.latestComments.map(
                        (cm) => Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              CircleAvatar(
                                radius: 12,
                                backgroundColor: c.surfaceRaised,
                                child: Text(
                                  cm.author.characters.first.toUpperCase(),
                                  style: const TextStyle(fontSize: 11),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  '${cm.author}: ${cm.text}',
                                  style: context.pkText.bodySmall,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
