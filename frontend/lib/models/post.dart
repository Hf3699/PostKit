class PostComment {
  final int? id;
  final String author;
  final String text;
  final String platform;
  final DateTime? createdAt;

  const PostComment({
    this.id,
    required this.author,
    required this.text,
    required this.platform,
    this.createdAt,
  });

  factory PostComment.fromJson(Map<String, dynamic> json) {
    return PostComment(
      id: json['id'] as int?,
      author: (json['author'] ?? json['author_name'] ?? 'User').toString(),
      text: (json['text'] ?? json['message'] ?? '').toString(),
      platform: (json['platform'] ?? 'instagram').toString().toLowerCase(),
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())
          : null,
    );
  }
}

class Post {
  final int id;
  final String? imageUrl;
  final String? imageBase64;
  final String caption;
  final String title;
  final String status; // published | scheduled | failed | partial | draft
  final DateTime? scheduledAt;
  final DateTime? publishedAt;
  final DateTime? createdAt;
  final Map<String, int> likesByPlatform;
  final Map<String, String> likesErrors;
  final Map<String, int> commentsCountByPlatform;
  final Map<String, String> commentsErrors;
  final List<PostComment> latestComments;

  const Post({
    required this.id,
    this.imageUrl,
    this.imageBase64,
    required this.caption,
    this.title = '',
    required this.status,
    this.scheduledAt,
    this.publishedAt,
    this.createdAt,
    this.likesByPlatform = const {},
    this.likesErrors = const {},
    this.commentsCountByPlatform = const {},
    this.commentsErrors = const {},
    this.latestComments = const [],
  });

  int get totalLikes =>
      likesByPlatform.values.fold<int>(0, (sum, v) => sum + v);

  factory Post.fromJson(Map<String, dynamic> json) {
    final rawLikes = json['likes_by_platform'];
    final likesMap = <String, int>{};
    if (rawLikes is Map) {
      rawLikes.forEach((k, v) {
        final count = v is num ? v.toInt() : int.tryParse(v.toString()) ?? 0;
        likesMap[k.toString().toLowerCase()] = count;
      });
    }

    final rawErrors = json['likes_errors'];
    final errorsMap = <String, String>{};
    if (rawErrors is Map) {
      rawErrors.forEach((k, v) {
        errorsMap[k.toString().toLowerCase()] = v.toString();
      });
    }

    Map<String, int> readCounts(Object? raw) {
      final result = <String, int>{};
      if (raw is Map) {
        raw.forEach((k, v) {
          if (v is num || int.tryParse(v.toString()) != null) {
            result[k.toString().toLowerCase()] = v is num
                ? v.toInt()
                : int.parse(v.toString());
          }
        });
      }
      return result;
    }

    final rawCommentErrors = json['comments_errors'];
    final commentErrors = <String, String>{};
    if (rawCommentErrors is Map) {
      rawCommentErrors.forEach((k, v) {
        commentErrors[k.toString().toLowerCase()] = v.toString();
      });
    }

    final rawComments = json['latest_comments'] as List? ?? [];
    final comments = rawComments
        .whereType<Map>()
        .map((c) => PostComment.fromJson(Map<String, dynamic>.from(c)))
        .take(3)
        .toList();

    return Post(
      id: (json['id'] as num?)?.toInt() ?? 0,
      imageUrl: json['image_url']?.toString(),
      imageBase64: json['image_base64']?.toString(),
      caption: (json['caption'] ?? json['brief'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      status: (json['status'] ?? 'draft').toString().toLowerCase(),
      scheduledAt: json['scheduled_at'] != null
          ? DateTime.tryParse(json['scheduled_at'].toString())
          : null,
      publishedAt: json['published_at'] != null
          ? DateTime.tryParse(json['published_at'].toString())
          : null,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())
          : null,
      likesByPlatform: likesMap,
      likesErrors: errorsMap,
      commentsCountByPlatform: readCounts(json['comments_count_by_platform']),
      commentsErrors: commentErrors,
      latestComments: comments,
    );
  }
}

String formatCompactCount(int value) {
  if (value >= 1000000) {
    return '${(value / 1000000).toStringAsFixed(1).replaceAll('.0', '')}M';
  }
  if (value >= 1000) {
    return '${(value / 1000).toStringAsFixed(1).replaceAll('.0', '')}K';
  }
  return '$value';
}

String formatPostDate(DateTime? dt) {
  if (dt == null) return '';
  final local = dt.toLocal();
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
  final amPm = local.hour >= 12 ? 'PM' : 'AM';
  final min = local.minute.toString().padLeft(2, '0');
  return '${months[local.month - 1]} ${local.day}, $hour:$min $amPm';
}
