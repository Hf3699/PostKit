import 'dart:convert' show base64Decode;
import 'dart:io' show Platform;
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:supabase_flutter/supabase_flutter.dart' hide MultipartFile;
import 'local_cache.dart';

/// API client for communicating with the Python FastAPI backend.
/// Automatically attaches the Supabase JWT token to every request.
class ApiClient {
  static String get _baseUrl {
    const envUrl = String.fromEnvironment('API_URL', defaultValue: '');
    if (envUrl.isNotEmpty) return envUrl;
    if (!kIsWeb && Platform.isAndroid) return 'http://10.0.2.2:8000';
    return 'http://localhost:8000';
  }

  late final Dio _dio;

  ApiClient() {
    _dio = Dio(
      BaseOptions(
        baseUrl: _baseUrl,
        connectTimeout: const Duration(seconds: 30),
        receiveTimeout: const Duration(seconds: 60),
        headers: {'Content-Type': 'application/json'},
      ),
    );

    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final auth = Supabase.instance.client.auth;
          var session = auth.currentSession;
          if (session != null && session.isExpired) {
            try {
              final res = await auth.refreshSession();
              session = res.session;
            } catch (_) {}
          }
          final token = session?.accessToken;
          if (token != null) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          return handler.next(options);
        },
      ),
    );
  }

  Future<void> ping() async {
    await _dio.get(
      '/health',
      options: Options(
        sendTimeout: const Duration(seconds: 8),
        receiveTimeout: const Duration(seconds: 8),
      ),
    );
  }

  // ─── User & Quota ─────────────────────────────────
  Future<Map<String, dynamic>> getProfile() async {
    final resp = await _dio.get('/api/user/profile');
    return Map<String, dynamic>.from(resp.data);
  }

  Future<Map<String, dynamic>> getHomeSummary() async {
    final resp = await _dio.get('/api/user/home-summary');
    return Map<String, dynamic>.from(resp.data);
  }

  Future<Map<String, dynamic>> getQuota() async {
    final resp = await _dio.get('/api/user/quota');
    return Map<String, dynamic>.from(resp.data);
  }

  Future<void> completeOnboarding() async {
    await _dio.post('/api/user/onboarding-complete');
  }

  Future<void> skipOnboarding() async {
    await _dio.post('/api/user/onboarding-skip');
  }

  // ─── AI Assistant Flow ────────────────────────────
  Future<Map<String, dynamic>> generateDraft({
    required String brief,
    String mode = 'full',
    String? template,
    int? templateId,
    String? toneOverride,
    String? lengthOverride,
    String timezone = 'Asia/Karachi',
    List<String> platforms = const ['instagram', 'facebook'],
    bool isTweak = false,
    int? postId,
    String tweakInstruction = '',
    Map<String, dynamic>? priorCopy,
    CancelToken? cancelToken,
  }) async {
    final resp = await _dio.post(
      '/api/assistant/generate-draft',
      cancelToken: cancelToken,
      data: {
        'brief': brief,
        'mode': mode,
        'template': ?template,
        'template_id': ?templateId,
        'tone_override': ?toneOverride,
        'length_override': ?lengthOverride,
        'timezone': timezone,
        'platforms': platforms,
        'is_tweak': isTweak,
        'post_id': ?postId,
        'tweak_instruction': tweakInstruction,
        'prior_copy': ?priorCopy,
      },
    );
    return Map<String, dynamic>.from(resp.data);
  }

  Future<Map<String, dynamic>> renderTemplatePostFree({
    required String headline,
    String subtext = '',
    String template = 'news',
    String cta = '',
  }) async {
    final resp = await _dio.post(
      '/api/assistant/render-template-post',
      data: {
        'headline': headline,
        'subtext': subtext,
        'template': template,
        'cta': cta,
      },
    );
    return Map<String, dynamic>.from(resp.data);
  }

  Future<Map<String, dynamic>> createPost({
    String brief = '',
    String kind = 'text',
    String template = 'news',
    String title = '',
    String caption = '',
  }) async {
    final resp = await _dio.post(
      '/api/posts/',
      data: {
        'brief': brief,
        'kind': kind,
        'template': template,
        'title': title,
        'caption': caption,
      },
    );
    return Map<String, dynamic>.from(resp.data);
  }

  Future<void> updatePostImage(int postId, String imageBase64) async {
    await _dio.put(
      '/api/posts/$postId/image',
      data: {'image_base64': imageBase64},
    );
  }

  Future<Map<String, dynamic>> reviseDraft({
    required String brief,
    required String instructions,
    required Map<String, dynamic> priorCopy,
    String template = 'news',
  }) async {
    final resp = await _dio.post(
      '/api/assistant/revise-draft',
      data: {
        'brief': brief,
        'instructions': instructions,
        'prior_copy': priorCopy,
        'template': template,
      },
    );
    return Map<String, dynamic>.from(resp.data);
  }

  Future<Uint8List> renderImage({
    required String template,
    required String title,
    required String description,
    required String cta,
    required String caption,
    required String brandJson,
    Uint8List? photoBytes,
    Uint8List? logoBytes,
  }) async {
    final form = FormData.fromMap({
      'template': template,
      'title': title,
      'description': description,
      'cta': cta,
      'caption': caption,
      'brand_json': brandJson,
      if (photoBytes != null)
        'photo': MultipartFile.fromBytes(photoBytes, filename: 'photo.png'),
      if (logoBytes != null)
        'logo': MultipartFile.fromBytes(logoBytes, filename: 'logo.png'),
    });
    final resp = await _dio.post<List<int>>(
      '/api/design/render',
      data: form,
      options: Options(responseType: ResponseType.bytes),
    );
    return Uint8List.fromList(resp.data!);
  }

  Future<List<Map<String, dynamic>>> searchStock(String query) async {
    final resp = await _dio.get(
      '/api/design/stock',
      queryParameters: {'q': query},
    );
    return List<Map<String, dynamic>>.from(resp.data);
  }

  // ─── Posts & Scheduling ───────────────────────────
  Future<List<Map<String, dynamic>>> getPosts({
    String status = 'all',
    int limit = 20,
  }) async {
    final resp = await _dio.get(
      '/api/posts/',
      queryParameters: {'status': status, 'limit': limit},
    );
    return List<Map<String, dynamic>>.from(resp.data);
  }

  Future<Map<String, dynamic>> schedulePost({
    required int postId,
    required String scheduledAt,
    String? caption,
    List<int> accountIds = const [],
    Map<String, dynamic> platformSettings = const {},
  }) async {
    final resp = await _dio.post(
      '/api/posts/$postId/schedule',
      data: {
        'scheduled_at': scheduledAt,
        'caption': ?caption,
        'account_ids': accountIds,
        'platform_settings': platformSettings,
      },
    );
    return Map<String, dynamic>.from(resp.data);
  }

  // ─── Publishing ───────────────────────────────────
  Future<Map<String, dynamic>> publishPost({
    required String caption,
    required List<int> accountIds,
    int? postId,
    String? imageUrl,
    String? imageBase64,
    Map<String, dynamic>? platformSettings,
  }) async {
    final resp = await _dio.post(
      '/api/publish/',
      data: {
        'caption': caption,
        'account_ids': accountIds,
        'post_id': ?postId,
        'image_url': ?imageUrl,
        'image_base64': ?imageBase64,
        'platform_settings': ?platformSettings,
      },
    );
    return Map<String, dynamic>.from(resp.data);
  }

  // ─── Inbox ────────────────────────────────────────
  Future<Map<String, dynamic>> getInbox() async {
    final resp = await _dio.get('/api/inbox/');
    return Map<String, dynamic>.from(resp.data);
  }

  Future<String> suggestReply(int commentId) async {
    final resp = await _dio.post('/api/inbox/$commentId/suggest-reply');
    return resp.data['suggested_reply'] as String;
  }

  Future<void> sendReply(int commentId, String replyText) async {
    await _dio.post(
      '/api/inbox/$commentId/reply',
      data: {'reply_text': replyText},
    );
  }

  Future<void> toggleAutoReply(bool enabled) async {
    await _dio.put('/api/inbox/auto-reply', data: {'enabled': enabled});
  }

  // ─── Templates ────────────────────────────────────
  Future<List<Map<String, dynamic>>> getTemplates() async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    final etag = userId == null
        ? null
        : await LocalCache.readString(userId, 'templates_etag');
    final resp = await _dio.get(
      '/api/templates/',
      options: Options(
        headers: {'If-None-Match': ?etag},
        validateStatus: (status) =>
            status != null && (status < 400 || status == 304),
      ),
    );
    if (resp.statusCode == 304 && userId != null) {
      final cached = await LocalCache.readList(userId, 'templates');
      if (cached != null) return cached;
      final refreshed = await _dio.get('/api/templates/');
      return List<Map<String, dynamic>>.from(refreshed.data);
    }
    final responseEtag = resp.headers.value('etag');
    if (userId != null && responseEtag != null) {
      await LocalCache.writeString(userId, 'templates_etag', responseEtag);
    }
    return List<Map<String, dynamic>>.from(resp.data);
  }

  Future<Map<String, dynamic>> createTemplate(Map<String, dynamic> data) async {
    final resp = await _dio.post('/api/templates/', data: data);
    return Map<String, dynamic>.from(resp.data);
  }

  Future<Map<String, dynamic>> updateTemplate(
    int id,
    Map<String, dynamic> data,
  ) async {
    final resp = await _dio.put('/api/templates/$id', data: data);
    return Map<String, dynamic>.from(resp.data);
  }

  // ─── Social Accounts ──────────────────────────────
  Future<List<Map<String, dynamic>>> getAccounts() async {
    final resp = await _dio.get('/api/social/accounts');
    return List<Map<String, dynamic>>.from(resp.data);
  }

  Future<Map<String, dynamic>> getMetaAuthUrl() async {
    final resp = await _dio.get('/api/social/meta/auth-url');
    return Map<String, dynamic>.from(resp.data);
  }

  Future<List<Map<String, dynamic>>> fetchMetaPages({
    required String code,
    String state = '',
  }) async {
    final resp = await _dio.post(
      '/api/social/meta/pages',
      data: {'code': code, 'state': state},
    );
    return List<Map<String, dynamic>>.from(resp.data['pages'] ?? []);
  }

  Future<void> saveSelectedMetaAccounts(
    List<Map<String, dynamic>> accounts,
  ) async {
    await _dio.post(
      '/api/social/meta/save-selected',
      data: {'accounts': accounts},
    );
  }

  Future<Map<String, dynamic>> getTwitterAuthUrl() async {
    final resp = await _dio.get('/api/social/twitter/auth-url');
    return Map<String, dynamic>.from(resp.data);
  }

  Future<Map<String, dynamic>> getLinkedInAuthUrl() async {
    final resp = await _dio.get('/api/social/linkedin/auth-url');
    return Map<String, dynamic>.from(resp.data);
  }

  Future<Map<String, dynamic>> connectLinkedIn({
    required String code,
    required String state,
  }) async {
    final resp = await _dio.post(
      '/api/social/linkedin/connect',
      data: {'code': code, 'state': state},
    );
    return Map<String, dynamic>.from(resp.data);
  }

  Future<Map<String, dynamic>> getTikTokAuthUrl() async {
    final resp = await _dio.get('/api/social/tiktok/auth-url');
    return Map<String, dynamic>.from(resp.data);
  }

  Future<Map<String, dynamic>> connectTikTok({
    required String code,
    required String state,
  }) async {
    final resp = await _dio.post(
      '/api/social/tiktok/connect',
      data: {'code': code, 'state': state},
    );
    return Map<String, dynamic>.from(resp.data);
  }

  Future<Map<String, dynamic>> getTikTokCreatorInfo(int accountId) async {
    final resp = await _dio.get(
      '/api/social/tiktok/creator-info',
      queryParameters: {'account_id': accountId},
    );
    return Map<String, dynamic>.from(resp.data);
  }

  Future<Map<String, dynamic>> getTikTokPublishStatus({
    required int accountId,
    required String publishId,
  }) async {
    final resp = await _dio.get(
      '/api/social/tiktok/status',
      queryParameters: {'account_id': accountId, 'publish_id': publishId},
    );
    return Map<String, dynamic>.from(resp.data);
  }

  Future<void> disconnectAccount(int accountId) async {
    await _dio.delete('/api/social/accounts/$accountId');
  }

  // ─── Brand Settings ───────────────────────────────
  Future<Map<String, dynamic>> getBrand() async {
    final resp = await _dio.get('/api/brand/');
    return Map<String, dynamic>.from(resp.data);
  }

  Future<Map<String, dynamic>> saveBrand(Map<String, dynamic> settings) async {
    final resp = await _dio.put('/api/brand/', data: settings);
    return Map<String, dynamic>.from(resp.data);
  }

  Future<Uint8List?> getLogo() async {
    final resp = await _dio.get('/api/brand/logo');
    final b64 = resp.data['logo_base64'] as String?;
    if (b64 == null || b64.isEmpty) return null;
    return base64Decode(b64);
  }

  Future<Map<String, dynamic>> uploadLogo(Uint8List bytes) async {
    final form = FormData.fromMap({
      'file': MultipartFile.fromBytes(bytes, filename: 'logo.png'),
    });
    final resp = await _dio.post('/api/brand/logo', data: form);
    return Map<String, dynamic>.from(resp.data);
  }
}
