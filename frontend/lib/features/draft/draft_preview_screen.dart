import 'dart:convert';
import '../../shared/widgets/pk_modal.dart';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import '../../app/theme.dart';
import '../../services/api_client.dart';
import '../profile/x_share_helper.dart';

class DraftPreviewScreen extends StatefulWidget {
  final Map<String, dynamic> initialDraft;
  const DraftPreviewScreen({super.key, required this.initialDraft});

  @override
  State<DraftPreviewScreen> createState() => _DraftPreviewScreenState();
}

class _DraftPreviewScreenState extends State<DraftPreviewScreen> {
  final _api = ApiClient();
  late final TextEditingController _captionPromptController;
  late final TextEditingController _captionFeedbackController;

  late String _caseType; // A | B | C | D | E
  late Map<String, dynamic> _copy;
  late String _template;
  int? _postId;

  Uint8List? _renderedImageBytes; // Case A or free template render
  Uint8List? _userImageBytes; // Case B/C/D user photo (never altered)

  late String _factsCheck;
  late String _conflictMessage;
  late String _userWordingCaption;
  late List<Map<String, dynamic>> _sources;
  late String _suggestion;
  int _tweaksRemaining = 3;

  List<Map<String, dynamic>> _accounts = [];
  Set<int> _selectedAccountIds = {};

  bool _scheduleMode = false;
  DateTime _scheduledAt = DateTime.now().add(const Duration(hours: 2));
  String _tiktokPrivacy = 'PUBLIC_TO_EVERYONE';
  bool _tiktokCommercial = false;

  bool _tweaking = false;
  bool _posting = false;
  bool _showCaptionPrompt = false;

  @override
  void initState() {
    super.initState();
    final d = widget.initialDraft;
    _caseType = (d['case_type'] ?? 'A').toString();
    _copy = Map<String, dynamic>.from(d['copy'] ?? {});
    _template = (d['template'] ?? 'news').toString();
    _postId = d['post_id'] as int?;
    _userImageBytes = d['user_image_bytes'] as Uint8List?;
    _showCaptionPrompt = d['show_caption_prompt'] == true;
    _captionPromptController = TextEditingController(
      text: (d['caption_prompt'] ?? '').toString(),
    );
    _captionFeedbackController = TextEditingController();

    final b64 = d['image_base64'] as String?;
    if (b64 != null && b64.isNotEmpty) {
      _renderedImageBytes = base64Decode(b64);
    }

    _factsCheck = (d['facts_check'] ?? 'not_needed').toString();
    _conflictMessage = (d['conflict_message'] ?? '').toString();
    _userWordingCaption = (d['user_wording_caption'] ?? '').toString();
    _sources = List<Map<String, dynamic>>.from(
      (d['sources'] as List? ?? []).map((e) => Map<String, dynamic>.from(e)),
    );
    _suggestion = (d['suggestion'] ?? '').toString();
    _tweaksRemaining = (d['tweaks_remaining'] ?? 3) as int;

    _loadAccounts();
  }

  Future<void> _loadAccounts() async {
    try {
      final list = await _api.getAccounts();
      if (mounted) {
        setState(() {
          _accounts = list;
          _selectedAccountIds = list.map((a) => a['id'] as int).toSet();
        });
      }
    } catch (_) {}
  }

  Uint8List? get _activeImage => _userImageBytes ?? _renderedImageBytes;
  bool get _hasImage => _activeImage != null;
  String get _caption => (_copy['caption'] ?? '').toString();

  Future<void> _runAiTweak({
    String? briefOverride,
    String? templateOverride,
    String? lengthOverride,
    String instruction = '',
  }) async {
    if (_tweaking) return;
    setState(() => _tweaking = true);
    try {
      final mode = _userImageBytes != null ? 'caption_only' : 'full';
      final res = await _api.generateDraft(
        brief: briefOverride?.trim().isNotEmpty == true
            ? briefOverride!.trim()
            : (_copy['title'] ?? _caption).toString().isEmpty
            ? 'Update post'
            : (_copy['title'] ?? _caption).toString(),
        mode: mode,
        template: templateOverride ?? _template,
        lengthOverride: lengthOverride,
        isTweak: _postId != null,
        postId: _postId,
        tweakInstruction: instruction,
        priorCopy: _copy,
      );
      if (!mounted) return;
      setState(() {
        _postId = res['post_id'] as int? ?? _postId;
        _template = (res['template'] ?? _template).toString();
        _copy = Map<String, dynamic>.from(res['copy'] ?? _copy);
        if (_userImageBytes == null && res['image_base64'] != null) {
          _renderedImageBytes = base64Decode(res['image_base64'] as String);
        }
        _tweaksRemaining = (res['tweaks_remaining'] ?? _tweaksRemaining) as int;
      });
    } on DioException catch (e) {
      if (mounted) {
        final msg = e.response?.statusCode == 429
            ? 'Free tweaks & daily AI quota reached.'
            : 'Could not update right now.';
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(msg)));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not write caption: $e')));
      }
    } finally {
      if (mounted) setState(() => _tweaking = false);
    }
  }

  @override
  void dispose() {
    _captionPromptController.dispose();
    _captionFeedbackController.dispose();
    super.dispose();
  }

  Future<void> _makeTemplateImageFree() async {
    setState(() => _tweaking = true);
    try {
      final res = await _api.renderTemplatePostFree(
        headline:
            (_copy['title'] ?? _caption.split('\n').first).toString().isEmpty
            ? 'New Update'
            : (_copy['title'] ?? _caption.split('\n').first).toString(),
        subtext: _caption.length > 80 ? _caption.substring(0, 80) : '',
        template: _template,
      );
      if (mounted && res['image_base64'] != null) {
        setState(() {
          _renderedImageBytes = base64Decode(res['image_base64'] as String);
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not render: $e')));
      }
    } finally {
      if (mounted) setState(() => _tweaking = false);
    }
  }

  Future<void> _addPhoto() async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 85,
    );
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    setState(() => _userImageBytes = bytes);
  }

  void _editCaptionSheet() {
    final ctrl = TextEditingController(text: _caption);
    final c = context.pkColors;
    showPkModalBottomSheet(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(PkRadius.sheet),
        ),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          20,
          20,
          MediaQuery.of(ctx).viewInsets.bottom + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Edit caption', style: context.pkText.titleLarge),
            const SizedBox(height: PkSpacing.sm),
            TextField(controller: ctrl, maxLines: 5, autofocus: true),
            const SizedBox(height: PkSpacing.md),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () {
                  setState(() => _copy['caption'] = ctrl.text);
                  Navigator.pop(ctx);
                },
                child: const Text('Save caption'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _swapTemplateSheet() {
    final c = context.pkColors;
    final templates = ['news', 'center', 'split', 'overlay', 'offer'];
    showPkModalBottomSheet(
      context: context,
      useSafeArea: true,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(PkRadius.sheet),
        ),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(PkSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Choose template', style: context.pkText.titleLarge),
            const SizedBox(height: PkSpacing.md),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: templates.map((t) {
                return ChoiceChip(
                  label: Text(t[0].toUpperCase() + t.substring(1)),
                  selected: _template == t,
                  onSelected: (_) {
                    Navigator.pop(ctx);
                    if (_caseType == 'E') {
                      setState(() => _template = t);
                      _makeTemplateImageFree();
                    } else {
                      _runAiTweak(
                        templateOverride: t,
                        instruction: 'Change template to $t',
                      );
                    }
                  },
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }

  void _showSourcesSheet() {
    final c = context.pkColors;
    showPkModalBottomSheet(
      context: context,
      useSafeArea: true,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(PkRadius.sheet),
        ),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(PkSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Verified sources', style: context.pkText.titleLarge),
            const SizedBox(height: PkSpacing.sm),
            ..._sources.map(
              (s) => ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.public_rounded, color: c.accent, size: 18),
                title: Text(
                  s['title'] ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  s['url'] ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: c.textSecondary, fontSize: 12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<String> _platformWarnings() {
    final warnings = <String>[];
    for (final a in _accounts.where(
      (a) => _selectedAccountIds.contains(a['id']),
    )) {
      final p = (a['platform'] ?? '').toString();
      if ((p == 'instagram' || p == 'tiktok') && !_hasImage) {
        warnings.add(
          '${p[0].toUpperCase()}${p.substring(1)} requires an image or video.',
        );
      }
      if (p == 'twitter' && _caption.length > 280) {
        warnings.add(
          'X (Twitter) trims captions to 280 characters (${_caption.length}/280).',
        );
      }
      if (p == 'linkedin' && _caption.length > 3000) {
        warnings.add(
          'LinkedIn trims captions to 3,000 characters (${_caption.length}/3000).',
        );
      }
    }
    return warnings;
  }

  Future<void> _submit() async {
    if (_posting) return;
    if (_accounts.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Connect an account in Profile to post.')),
      );
      return;
    }
    if (_selectedAccountIds.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select at least one social account.')),
      );
      return;
    }

    setState(() => _posting = true);
    try {
      // Ensure non-AI posts are persisted before scheduling/publishing
      if (_postId == null) {
        final created = await _api.createPost(
          kind: _hasImage ? 'image' : 'text',
          template: _template,
          title: (_copy['title'] ?? '').toString(),
          caption: _caption,
        );
        _postId = created['post_id'] as int?;
      }

      if (_postId != null && _activeImage != null) {
        await _api.updatePostImage(_postId!, base64Encode(_activeImage!));
      }

      if (_scheduleMode && _postId != null) {
        await _api.schedulePost(
          postId: _postId!,
          scheduledAt: _scheduledAt.toIso8601String(),
          caption: _caption,
          accountIds: _selectedAccountIds.toList(),
          platformSettings: {
            'tiktok_privacy': _tiktokPrivacy,
            'tiktok_commercial': _tiktokCommercial,
          },
        );
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('Post scheduled!')));
          context.pop(true);
        }
      } else {
        final resp = await _api.publishPost(
          caption: _caption.isEmpty ? ' ' : _caption,
          accountIds: _selectedAccountIds.toList(),
          postId: _postId,
          imageBase64: _activeImage != null
              ? base64Encode(_activeImage!)
              : null,
          platformSettings: {
            'tiktok_privacy': _tiktokPrivacy,
            'tiktok_commercial': _tiktokCommercial,
          },
        );
        if (mounted) {
          _showResultSheet(
            List<Map<String, dynamic>>.from(resp['results'] ?? []),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Post failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _posting = false);
    }
  }

  void _showResultSheet(List<Map<String, dynamic>> results) {
    final c = context.pkColors;
    showPkModalBottomSheet(
      context: context,
      useSafeArea: true,
      backgroundColor: c.surface,
      isDismissible: false,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(PkRadius.sheet),
        ),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(PkSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Publishing results', style: context.pkText.titleLarge),
            const SizedBox(height: PkSpacing.md),
            ...results.map((r) {
              final ok = r['status'] == 'posted';
              return ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  ok ? Icons.check_circle_rounded : Icons.error_rounded,
                  color: ok ? c.success : c.danger,
                ),
                title: Text('${r['platform']} • ${r['account']}'),
                subtitle: ok
                    ? (r['message'] == null
                          ? null
                          : Text(r['message'].toString()))
                    : Text(r['error'] ?? 'Failed'),
                trailing: ok
                    ? Text('Posted', style: TextStyle(color: c.success))
                    : TextButton(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _submit();
                        },
                        child: const Text('Retry'),
                      ),
              );
            }),
            const SizedBox(height: PkSpacing.md),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  context.pop(true);
                },
                child: const Text('Done'),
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
    final warnings = _platformWarnings();

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => context.pop(),
        ),
        title: const Text('Preview'),
        actions: [
          IconButton(
            icon: const Icon(Icons.close_rounded),
            onPressed: () => context.pop(),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              PkSpacing.md,
              PkSpacing.xs,
              PkSpacing.md,
              PkSpacing.md,
            ),
            children: [
              // Fact-check banners
              if (_factsCheck == 'verified')
                Padding(
                  padding: const EdgeInsets.only(bottom: PkSpacing.sm),
                  child: ActionChip(
                    avatar: Icon(
                      Icons.verified_rounded,
                      size: 16,
                      color: c.success,
                    ),
                    label: Text(
                      _sources.isNotEmpty
                          ? 'Verified from the web • ${_sources.first['title']}'
                          : 'Verified from the web',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onPressed: _sources.isNotEmpty ? _showSourcesSheet : null,
                  ),
                ),

              if (_factsCheck == 'conflict')
                Card(
                  margin: const EdgeInsets.only(bottom: PkSpacing.sm),
                  child: Padding(
                    padding: const EdgeInsets.all(PkSpacing.sm),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.warning_amber_rounded,
                              color: c.warning,
                              size: 18,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _conflictMessage.isEmpty
                                    ? 'Verified date differs from your text.'
                                    : _conflictMessage,
                                style: context.pkText.bodySmall,
                              ),
                            ),
                          ],
                        ),
                        if (_userWordingCaption.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          TextButton(
                            onPressed: () => setState(() {
                              _copy['caption'] = _userWordingCaption;
                              _factsCheck = 'not_needed';
                            }),
                            child: const Text('Use my wording instead'),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),

              if (_factsCheck == 'unverified')
                Padding(
                  padding: const EdgeInsets.only(bottom: PkSpacing.sm),
                  child: Chip(
                    avatar: Icon(
                      Icons.info_outline_rounded,
                      size: 16,
                      color: c.warning,
                    ),
                    label: const Text(
                      "Couldn't verify this. Check details before posting.",
                    ),
                  ),
                ),

              // Image Preview (Case A template render OR Case B/C/D user photo)
              if (_hasImage) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(PkRadius.card),
                  child: Image.memory(_activeImage!, fit: BoxFit.cover),
                ),
                const SizedBox(height: PkSpacing.sm),
              ] else ...[
                // Case E text-only option to create a free template image
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(PkSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Text-only post',
                          style: context.pkText.titleSmall,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Need an image for Instagram or TikTok? Create one free with no AI.',
                          style: context.pkText.bodySmall?.copyWith(
                            color: c.textSecondary,
                          ),
                        ),
                        const SizedBox(height: PkSpacing.sm),
                        Wrap(
                          spacing: 8,
                          children: [
                            OutlinedButton(
                              onPressed: _tweaking
                                  ? null
                                  : _makeTemplateImageFree,
                              child: const Text(
                                'Make an image from a template',
                              ),
                            ),
                            TextButton(
                              onPressed: () => context.push('/templates/edit'),
                              child: const Text('Open in Design'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: PkSpacing.sm),
              ],

              if (_showCaptionPrompt) ...[
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(PkSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Write a caption with AI',
                          style: context.pkText.titleSmall,
                        ),
                        const SizedBox(height: PkSpacing.xs),
                        TextField(
                          controller: _captionPromptController,
                          minLines: 1,
                          maxLines: 3,
                          textInputAction: TextInputAction.done,
                          decoration: const InputDecoration(
                            hintText: 'What should the caption say?',
                          ),
                        ),
                        if (_caption.isNotEmpty) ...[
                          const SizedBox(height: PkSpacing.sm),
                          TextField(
                            controller: _captionFeedbackController,
                            minLines: 1,
                            maxLines: 3,
                            textInputAction: TextInputAction.done,
                            decoration: const InputDecoration(
                              labelText: 'Improve this caption',
                              hintText: 'What should change or be fixed?',
                            ),
                          ),
                        ],
                        const SizedBox(height: PkSpacing.sm),
                        Align(
                          alignment: Alignment.centerRight,
                          child: FilledButton.tonalIcon(
                            onPressed: _tweaking
                                ? null
                                : () {
                                    final prompt = _captionPromptController.text
                                        .trim();
                                    if (prompt.isEmpty) {
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        const SnackBar(
                                          content: Text('Add a prompt first.'),
                                        ),
                                      );
                                      return;
                                    }
                                    if (_caption.isEmpty) {
                                      _runAiTweak(briefOverride: prompt);
                                    } else {
                                      final feedback =
                                          _captionFeedbackController.text
                                              .trim();
                                      if (feedback.isEmpty) {
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              'Describe what to change first.',
                                            ),
                                          ),
                                        );
                                        return;
                                      }
                                      _runAiTweak(
                                        briefOverride: prompt,
                                        instruction:
                                            'Revise the caption based on this feedback: $feedback',
                                      );
                                    }
                                  },
                            icon: const Icon(Icons.auto_awesome_rounded),
                            label: Text(
                              _caption.isEmpty
                                  ? 'Write caption'
                                  : 'Regenerate caption',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: PkSpacing.sm),
              ],

              // Editable Caption Card
              if (_caption.isNotEmpty || _caseType != 'D')
                Card(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(PkRadius.card),
                    onTap: _editCaptionSheet,
                    child: Padding(
                      padding: const EdgeInsets.all(PkSpacing.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Caption',
                                style: context.pkText.labelMedium?.copyWith(
                                  color: c.textSecondary,
                                ),
                              ),
                              Icon(
                                Icons.edit_outlined,
                                size: 16,
                                color: c.textSecondary,
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _caption.isEmpty
                                ? 'Tap to add a caption...'
                                : _caption,
                            style: context.pkText.bodyMedium,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: PkSpacing.sm),

              // Quick tweak chips
              if (_tweaking)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: LinearProgressIndicator(),
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (_caseType == 'A' || _caseType == 'E')
                      ActionChip(
                        label: const Text('Change template'),
                        onPressed: _swapTemplateSheet,
                      ),
                    if (_caseType == 'A' || _caseType == 'B') ...[
                      ActionChip(
                        label: const Text('Shorter'),
                        onPressed: () => _runAiTweak(
                          lengthOverride: 'Short',
                          instruction: 'Make it shorter',
                        ),
                      ),
                      ActionChip(
                        label: const Text('Longer'),
                        onPressed: () => _runAiTweak(
                          lengthOverride: 'Long',
                          instruction: 'Make it longer',
                        ),
                      ),
                      ActionChip(
                        label: const Text('More hype'),
                        onPressed: () =>
                            _runAiTweak(instruction: 'Make it more hype'),
                      ),
                      ActionChip(
                        label: Text('Regenerate ($_tweaksRemaining free)'),
                        onPressed: () => _runAiTweak(instruction: 'Regenerate'),
                      ),
                    ],
                    if (!_hasImage)
                      ActionChip(
                        label: const Text('Add photo'),
                        onPressed: _addPhoto,
                      ),
                    if (_userImageBytes != null && _caption.isEmpty)
                      ActionChip(
                        label: const Text('Add AI caption'),
                        onPressed: () =>
                            _runAiTweak(instruction: 'Write a caption'),
                      ),
                    if (_userImageBytes != null && _caption.isNotEmpty)
                      ActionChip(
                        label: const Text('Remove caption'),
                        onPressed: () => setState(() => _copy['caption'] = ''),
                      ),
                  ],
                ),

              // Optional 1-line AI suggestion chip
              if (_suggestion.isNotEmpty) ...[
                const SizedBox(height: PkSpacing.sm),
                ActionChip(
                  avatar: Icon(
                    Icons.lightbulb_outline,
                    size: 16,
                    color: c.accent,
                  ),
                  label: Text(
                    _suggestion,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onPressed: () => _runAiTweak(instruction: _suggestion),
                ),
              ],
              const SizedBox(height: PkSpacing.lg),

              // Account chips
              Text('Post to', style: context.pkText.titleSmall),
              const SizedBox(height: PkSpacing.xs),
              if (_accounts.isEmpty)
                Text(
                  'No accounts connected yet. Connect one in Profile.',
                  style: context.pkText.bodySmall?.copyWith(
                    color: c.textSecondary,
                  ),
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _accounts.map((a) {
                    final id = a['id'] as int;
                    return FilterChip(
                      label: Text('${a['platform']} • ${a['account_name']}'),
                      selected: _selectedAccountIds.contains(id),
                      onSelected: (v) {
                        setState(() {
                          if (v) {
                            _selectedAccountIds.add(id);
                          } else {
                            _selectedAccountIds.remove(id);
                          }
                        });
                      },
                    );
                  }).toList(),
                ),

              // Per-platform warnings
              if (warnings.isNotEmpty) ...[
                const SizedBox(height: PkSpacing.sm),
                ...warnings.map(
                  (w) => Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      children: [
                        Icon(Icons.info_outline, size: 16, color: c.warning),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            w,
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
              const SizedBox(height: PkSpacing.md),

              // X (Twitter): manual share, not a connected account
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(PkSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.alternate_email_rounded, size: 18),
                          const SizedBox(width: 8),
                          Text(
                            'Share to X (manual)',
                            style: context.pkText.titleSmall,
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'X has no free automatic posting. PostKit opens X with your caption ready and you tap Post yourself. '
                        'Images are not attached automatically, and PostKit cannot track likes, comments or reach for X posts.',
                        style: context.pkText.bodySmall?.copyWith(
                          color: c.textSecondary,
                        ),
                      ),
                      if (_caption.length > 280) ...[
                        const SizedBox(height: 6),
                        Text(
                          'This caption is ${_caption.length} characters. X allows 280 on free accounts.',
                          style: context.pkText.bodySmall?.copyWith(
                            color: c.warning,
                          ),
                        ),
                      ],
                      const SizedBox(height: PkSpacing.sm),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          if (_hasImage)
                            OutlinedButton.icon(
                              onPressed: () =>
                                  saveImageForX(context, _activeImage!),
                              icon: const Icon(Icons.download_rounded),
                              label: const Text('Save image'),
                            ),
                          FilledButton.icon(
                            onPressed: () => openXCompose(context, _caption),
                            icon: const Icon(Icons.open_in_new_rounded),
                            label: const Text('Open X with caption'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: PkSpacing.md),

              // Post now / Schedule toggle
              Card(
                child: SwitchListTile(
                  title: const Text(
                    'Schedule for later',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    _scheduleMode
                        ? '${_scheduledAt.month}/${_scheduledAt.day} at ${_scheduledAt.hour}:${_scheduledAt.minute.toString().padLeft(2, '0')}'
                        : 'Posting immediately',
                    style: TextStyle(color: c.textSecondary, fontSize: 13),
                  ),
                  value: _scheduleMode,
                  onChanged: (val) async {
                    setState(() => _scheduleMode = val);
                    if (val) {
                      final date = await showDatePicker(
                        context: context,
                        initialDate: _scheduledAt,
                        firstDate: DateTime.now(),
                        lastDate: DateTime.now().add(const Duration(days: 90)),
                      );
                      if (date != null && mounted) {
                        setState(
                          () => _scheduledAt = DateTime(
                            date.year,
                            date.month,
                            date.day,
                            _scheduledAt.hour,
                            _scheduledAt.minute,
                          ),
                        );
                      }
                    }
                  },
                ),
              ),
              const SizedBox(height: PkSpacing.xs),

              // Collapsed Platform settings
              Card(
                child: ExpansionTile(
                  title: const Text(
                    'Platform settings',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                  ),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'TikTok privacy',
                            style: TextStyle(
                              color: c.textSecondary,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 6),
                          DropdownButtonFormField<String>(
                            initialValue: _tiktokPrivacy,
                            items: const [
                              DropdownMenuItem(
                                value: 'PUBLIC_TO_EVERYONE',
                                child: Text('Public'),
                              ),
                              DropdownMenuItem(
                                value: 'MUTUAL_FOLLOW_FRIENDS',
                                child: Text('Friends'),
                              ),
                              DropdownMenuItem(
                                value: 'SELF_ONLY',
                                child: Text('Private'),
                              ),
                            ],
                            onChanged: (v) {
                              if (v != null) {
                                setState(() => _tiktokPrivacy = v);
                              }
                            },
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'TikTok only allows public posts from apps it has approved. Until PostKit is approved, TikTok posts are sent as private (only you can see them).',
                            style: TextStyle(
                              color: c.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 8),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text(
                              'Commercial content disclosure',
                              style: TextStyle(fontSize: 14),
                            ),
                            value: _tiktokCommercial,
                            onChanged: (v) =>
                                setState(() => _tiktokCommercial = v),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: PkSpacing.lg),
            ],
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            PkSpacing.md,
            PkSpacing.xs,
            PkSpacing.md,
            PkSpacing.sm,
          ),
          child: Align(
            alignment: Alignment.center,
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _posting ? null : _submit,
                  child: _posting
                      ? SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: c.onAccent,
                          ),
                        )
                      : Text(_scheduleMode ? 'Schedule post' : 'Post'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
