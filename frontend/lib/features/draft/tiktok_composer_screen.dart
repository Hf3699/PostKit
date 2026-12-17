import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../app/theme.dart';
import '../../services/api_client.dart';

const _musicUrl =
    'https://www.tiktok.com/legal/page/global/music-usage-confirmation/en';
const _brandedUrl = 'https://www.tiktok.com/legal/page/global/bc-policy/en';

const _privacyLabels = {
  'PUBLIC_TO_EVERYONE': 'Everyone',
  'MUTUAL_FOLLOW_FRIENDS': 'Friends',
  'FOLLOWER_OF_CREATOR': 'Followers',
  'SELF_ONLY': 'Only me',
};

/// TikTok Direct Post screen. It follows TikTok's content sharing guidelines:
/// the account is named, the privacy choice has no default, interactions are
/// off by default, commercial disclosure is explicit, and the consent line sits
/// right above the publish button. Pops with a list of publish results, or null
/// when the user backs out without posting.
class TikTokComposerScreen extends StatefulWidget {
  final int accountId;
  final String accountName;
  final String caption;
  final Uint8List imageBytes;

  const TikTokComposerScreen({
    super.key,
    required this.accountId,
    required this.accountName,
    required this.caption,
    required this.imageBytes,
  });

  @override
  State<TikTokComposerScreen> createState() => _TikTokComposerScreenState();
}

class _TikTokComposerScreenState extends State<TikTokComposerScreen> {
  final _api = ApiClient();
  late final TextEditingController _captionController;
  late final TapGestureRecognizer _musicTap;
  late final TapGestureRecognizer _brandedTap;

  bool _loading = true;
  String? _loadError;
  Map<String, dynamic>? _info;

  String? _privacy; // no default: the user must choose
  bool _allowComment = false;
  bool _commercial = false;
  bool _yourBrand = false;
  bool _branded = false;

  bool _publishing = false;
  List<Map<String, dynamic>>? _results;
  String? _statusText;
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    _captionController = TextEditingController(text: widget.caption);
    _musicTap = TapGestureRecognizer()..onTap = () => _open(_musicUrl);
    _brandedTap = TapGestureRecognizer()..onTap = () => _open(_brandedUrl);
    _load();
  }

  @override
  void dispose() {
    _disposed = true;
    _captionController.dispose();
    _musicTap.dispose();
    _brandedTap.dispose();
    super.dispose();
  }

  String _errorText(Object e) {
    if (e is DioException) {
      final data = e.response?.data;
      final detail = data is Map ? data['detail'] : null;
      return (detail ?? e.message ?? e).toString();
    }
    return e.toString();
  }

  Future<void> _open(String url) async {
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final info = await _api.getTikTokCreatorInfo(widget.accountId);
      if (!mounted) return;
      setState(() => _info = info);
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadError = _errorText(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<String> get _privacyOptions =>
      List<String>.from(_info?['privacy_level_options'] ?? const []);

  bool get _commentLocked => _info?['comment_disabled'] == true;
  bool get _disclosureIncomplete => _commercial && !_yourBrand && !_branded;

  bool get _canPublish =>
      _info != null &&
      !_publishing &&
      _results == null &&
      _privacy != null &&
      !_disclosureIncomplete &&
      _captionController.text.trim().isNotEmpty;

  String? get _disclosureLabel {
    if (!_commercial) return null;
    if (_branded) return "Your photo will be labeled as 'Paid partnership'";
    if (_yourBrand) return "Your photo will be labeled as 'Promotional content'";
    return null;
  }

  void _onBrandedChanged(bool v) {
    setState(() {
      _branded = v;
      // Branded content can never be private.
      if (v && _privacy == 'SELF_ONLY') _privacy = null;
    });
    if (v && _privacy == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Branded content visibility cannot be set to private. Choose who can view this post.',
          ),
        ),
      );
    }
  }

  Future<void> _publish() async {
    if (!_canPublish) return;
    setState(() {
      _publishing = true;
      _statusText = null;
    });
    try {
      final resp = await _api.publishPost(
        caption: _captionController.text.trim(),
        accountIds: [widget.accountId],
        imageBase64: base64Encode(widget.imageBytes),
        platformSettings: {
          'tiktok_privacy': _privacy,
          'tiktok_comment': _allowComment && !_commentLocked,
          'tiktok_commercial': _commercial,
          'tiktok_your_brand': _commercial && _yourBrand,
          'tiktok_branded': _commercial && _branded,
          'tiktok_consent': true,
        },
      );
      final results = List<Map<String, dynamic>>.from(resp['results'] ?? []);
      if (!mounted) return;
      setState(() => _results = results);
      final first = results.isNotEmpty ? results.first : null;
      if (first != null &&
          first['status'] == 'posted' &&
          first['post_id'] != null) {
        unawaited(_pollStatus(first['post_id'].toString()));
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Post failed: ${_errorText(e)}')));
    } finally {
      if (mounted) setState(() => _publishing = false);
    }
  }

  Future<void> _pollStatus(String publishId) async {
    for (var i = 0; i < 20 && !_disposed; i++) {
      try {
        final s = await _api.getTikTokPublishStatus(
          accountId: widget.accountId,
          publishId: publishId,
        );
        final status = (s['status'] ?? '').toString();
        if (_disposed) return;
        if (status == 'PUBLISH_COMPLETE') {
          setState(() => _statusText = 'Published on TikTok.');
          return;
        }
        if (status == 'SEND_TO_USER_INBOX') {
          setState(
            () => _statusText = 'Sent to your TikTok inbox. Open TikTok to finish.',
          );
          return;
        }
        if (status == 'FAILED') {
          setState(
            () => _statusText =
                "TikTok couldn't publish this post${s['fail_reason'] == null ? '' : ' (${s['fail_reason']})'}.",
          );
          return;
        }
        setState(() => _statusText = 'TikTok is processing your post…');
      } catch (_) {
        // Status is informational; keep the last message and try again.
      }
      await Future<void>.delayed(const Duration(seconds: 3));
    }
    if (!_disposed && mounted) {
      setState(
        () => _statusText =
            'Still processing. It can take a few minutes to appear on your profile.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pkColors;
    final done = _results != null;

    return PopScope(
      canPop: !_publishing,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Post to TikTok'),
          leading: IconButton(
            icon: const Icon(Icons.close_rounded),
            onPressed: _publishing
                ? null
                : () => context.pop(_results),
          ),
        ),
        body: SafeArea(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _loadError != null
              ? _buildLoadError(c)
              : Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 680),
                    child: ListView(
                      padding: const EdgeInsets.all(PkSpacing.md),
                      children: done ? _buildDone(c) : _buildForm(c),
                    ),
                  ),
                ),
        ),
      ),
    );
  }

  Widget _buildLoadError(PostKitColors c) {
    return Padding(
      padding: const EdgeInsets.all(PkSpacing.lg),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.error_outline_rounded, color: c.danger, size: 40),
          const SizedBox(height: PkSpacing.sm),
          Text(
            "TikTok isn't ready to post right now.",
            style: context.pkText.titleMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            _loadError!,
            style: context.pkText.bodyMedium?.copyWith(color: c.textSecondary),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: PkSpacing.md),
          Wrap(
            spacing: 8,
            children: [
              OutlinedButton(onPressed: _load, child: const Text('Try again')),
              TextButton(
                onPressed: () => context.pop(null),
                child: const Text('Close'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  List<Widget> _buildDone(PostKitColors c) {
    final r = _results!.isNotEmpty ? _results!.first : <String, dynamic>{};
    final ok = r['status'] == 'posted';
    return [
      const SizedBox(height: PkSpacing.lg),
      Icon(
        ok ? Icons.check_circle_rounded : Icons.error_rounded,
        color: ok ? c.success : c.danger,
        size: 48,
      ),
      const SizedBox(height: PkSpacing.sm),
      Text(
        ok ? 'Sent to TikTok' : 'TikTok post failed',
        style: context.pkText.titleLarge,
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: 8),
      Text(
        ok
            ? (r['message'] ??
                      'It may take a few minutes to process and appear on your profile.')
                  .toString()
            : (r['error'] ?? 'Something went wrong.').toString(),
        style: context.pkText.bodyMedium?.copyWith(color: c.textSecondary),
        textAlign: TextAlign.center,
      ),
      if (ok && _statusText != null) ...[
        const SizedBox(height: 12),
        Text(
          _statusText!,
          style: context.pkText.titleSmall,
          textAlign: TextAlign.center,
        ),
      ],
      const SizedBox(height: PkSpacing.lg),
      FilledButton(
        onPressed: () => context.pop(_results),
        child: const Text('Done'),
      ),
    ];
  }

  List<Widget> _buildForm(PostKitColors c) {
    final info = _info!;
    final nickname = (info['nickname'] ?? widget.accountName).toString();
    final audited = info['audited'] == true;

    return [
      // 1. Which account will receive the post
      Row(
        children: [
          const Icon(Icons.music_note_rounded),
          const SizedBox(width: 8),
          Expanded(
            child: Text.rich(
              TextSpan(
                text: 'Posting to TikTok as ',
                style: context.pkText.bodyMedium,
                children: [
                  TextSpan(
                    text: nickname,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      if (!audited) ...[
        const SizedBox(height: PkSpacing.sm),
        Container(
          padding: const EdgeInsets.all(PkSpacing.sm),
          decoration: BoxDecoration(
            color: c.surfaceRaised,
            borderRadius: BorderRadius.circular(PkRadius.card),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline_rounded, size: 18, color: c.warning),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'PostKit is still waiting for TikTok approval, so for now every post is sent as private (only you can see it).',
                  style: context.pkText.bodySmall,
                ),
              ),
            ],
          ),
        ),
      ],
      const SizedBox(height: PkSpacing.md),

      // 2. Content preview
      Text('Preview', style: context.pkText.titleSmall),
      const SizedBox(height: 6),
      ClipRRect(
        borderRadius: BorderRadius.circular(PkRadius.card),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 320),
          child: Image.memory(widget.imageBytes, fit: BoxFit.contain),
        ),
      ),
      const SizedBox(height: PkSpacing.md),

      // 3. Title (editable)
      TextField(
        controller: _captionController,
        maxLength: 4000,
        minLines: 2,
        maxLines: 6,
        onChanged: (_) => setState(() {}),
        decoration: const InputDecoration(
          labelText: 'Title and description',
          helperText: 'The first line becomes the title (up to 90 characters).',
          border: OutlineInputBorder(),
        ),
      ),
      const SizedBox(height: PkSpacing.sm),

      // 4. Privacy, no default
      Text('Who can view this post', style: context.pkText.titleSmall),
      const SizedBox(height: 6),
      DropdownButtonFormField<String>(
        key: ValueKey('privacy-$_privacy-$_branded'),
        initialValue: _privacy,
        isExpanded: true,
        hint: const Text('Select who can view this post'),
        items: [
          for (final option in _privacyOptions)
            DropdownMenuItem(
              value: option,
              enabled: !(option == 'SELF_ONLY' && _branded),
              child: Text(
                _privacyLabels[option] ?? option,
                style: (option == 'SELF_ONLY' && _branded)
                    ? TextStyle(color: c.textSecondary)
                    : null,
              ),
            ),
        ],
        onChanged: (v) => setState(() => _privacy = v),
        decoration: const InputDecoration(border: OutlineInputBorder()),
      ),
      if (_branded)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            'Branded content visibility cannot be set to private.',
            style: context.pkText.bodySmall?.copyWith(color: c.textSecondary),
          ),
        ),
      const SizedBox(height: PkSpacing.sm),

      // 5. Interactions (photo posts: comments only), off by default
      Text('Allow users to', style: context.pkText.titleSmall),
      CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        title: const Text('Comment'),
        subtitle: _commentLocked
            ? const Text('Comments are turned off in your TikTok settings.')
            : null,
        value: _allowComment && !_commentLocked,
        onChanged: _commentLocked
            ? null
            : (v) => setState(() => _allowComment = v ?? false),
      ),

      // 6. Commercial content disclosure, off by default
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Disclose post content'),
        subtitle: const Text(
          'Turn on to disclose that this post promotes goods or services.',
        ),
        value: _commercial,
        onChanged: (v) => setState(() {
          _commercial = v;
          if (!v) {
            _yourBrand = false;
            _branded = false;
          }
        }),
      ),
      if (_commercial) ...[
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: const Text('Your brand'),
          subtitle: const Text('You are promoting yourself or your own business.'),
          value: _yourBrand,
          onChanged: (v) => setState(() => _yourBrand = v ?? false),
        ),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: const Text('Branded content'),
          subtitle: const Text('You are promoting another brand or a third party.'),
          value: _branded,
          onChanged: (v) => _onBrandedChanged(v ?? false),
        ),
        if (_disclosureLabel != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(_disclosureLabel!, style: context.pkText.bodySmall),
          ),
        if (_disclosureIncomplete)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              'You need to indicate if your content promotes yourself, a third party, or both.',
              style: context.pkText.bodySmall?.copyWith(color: c.warning),
            ),
          ),
      ],
      const SizedBox(height: PkSpacing.md),

      // 7. Consent, directly above the publish button
      Text.rich(
        TextSpan(
          style: context.pkText.bodySmall,
          children: _branded
              ? [
                  const TextSpan(text: "By posting, you agree to TikTok's "),
                  TextSpan(
                    text: 'Branded Content Policy',
                    style: const TextStyle(decoration: TextDecoration.underline),
                    recognizer: _brandedTap,
                  ),
                  const TextSpan(text: ' and '),
                  TextSpan(
                    text: 'Music Usage Confirmation',
                    style: const TextStyle(decoration: TextDecoration.underline),
                    recognizer: _musicTap,
                  ),
                  const TextSpan(text: '.'),
                ]
              : [
                  const TextSpan(text: "By posting, you agree to TikTok's "),
                  TextSpan(
                    text: 'Music Usage Confirmation',
                    style: const TextStyle(decoration: TextDecoration.underline),
                    recognizer: _musicTap,
                  ),
                  const TextSpan(text: '.'),
                ],
        ),
      ),
      const SizedBox(height: PkSpacing.sm),
      FilledButton(
        onPressed: _canPublish ? _publish : null,
        child: _publishing
            ? const SizedBox(
                height: 18,
                width: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Text('Post to TikTok'),
      ),
      const SizedBox(height: 8),
      Text(
        'After you post, TikTok may take a few minutes to process your post before it appears on your profile.',
        style: context.pkText.bodySmall?.copyWith(color: c.textSecondary),
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: PkSpacing.lg),
    ];
  }
}
