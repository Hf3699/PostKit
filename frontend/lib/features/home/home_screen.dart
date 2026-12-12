import 'dart:async';
import '../../shared/widgets/pk_modal.dart';
import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../app/router.dart';
import '../../app/theme.dart';
import '../../models/post.dart';
import '../../services/api_client.dart';
import '../../services/local_cache.dart';
import '../../shared/widgets/pk_card.dart';
import '../../shared/widgets/pk_floating_nav.dart';
import '../../shared/widgets/pk_state_views.dart';
import '../brand/brand_kit_helpers.dart';
import 'widgets/recent_post_card.dart';

enum _CaptionMode { aiWrites, userWrites, noCaption }

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final _api = ApiClient();
  final _briefController = TextEditingController();
  final _focusNode = FocusNode();

  Map<String, dynamic>? _quota;
  List<Map<String, dynamic>> _recentPosts = [];
  bool _generating = false;
  bool _loadingFeed = true;
  bool _showBrandReminder = false;
  Object? _feedError;

  // One-box composer state
  Uint8List? _attachedImage;
  _CaptionMode _captionMode = _CaptionMode.aiWrites;
  String? _customTemplate;
  String? _customTone;
  String _loadingStage = 'Checking the facts...';
  Timer? _stageTimer;
  CancelToken? _cancelToken;

  static const _examples = [
    "Tomorrow we're closed",
    'New shoes arrived, 20% off this weekend',
    'Create a promotional post for our cafe',
  ];

  @override
  void initState() {
    super.initState();
    _briefController.addListener(() => setState(() {}));
    _loadData();
  }

  @override
  void dispose() {
    _stageTimer?.cancel();
    _cancelToken?.cancel();
    _briefController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    final cached = userId == null
        ? null
        : await LocalCache.readMap(userId, 'home_summary');
    if (!mounted) return;
    final hasCachedData = cached != null;
    setState(() {
      _loadingFeed = !hasCachedData;
      _feedError = null;
    });
    if (cached != null) {
      _applyHomeSummary(cached);
    }
    try {
      final summary = await _api.getHomeSummary();
      if (!mounted) return;
      if (userId != null) {
        await LocalCache.write(userId, 'home_summary', summary);
      }
      _applyHomeSummary(summary);
    } catch (e) {
      if (mounted && !hasCachedData) setState(() => _feedError = e);
    } finally {
      if (mounted) setState(() => _loadingFeed = false);
    }
  }

  void _applyHomeSummary(Map<String, dynamic> summary) {
    final user = Map<String, dynamic>.from(summary['user'] as Map? ?? const {});
    setState(() {
      _quota = Map<String, dynamic>.from(summary['quota'] as Map);
      _recentPosts = (summary['recent_posts'] as List)
          .map((post) => Map<String, dynamic>.from(post as Map))
          .toList();
      _showBrandReminder = user['onboarding_skipped'] == true;
    });
    ref
        .read(unreadInboxCountProvider.notifier)
        .setCount((summary['unread_count'] ?? 0) as int);
  }

  Future<void> _openDraft(Map<String, dynamic> draft) async {
    final published = await context.push<bool>('/draft-preview', extra: draft);
    if (!mounted) return;
    if (published == true) {
      _briefController.clear();
      setState(() => _attachedImage = null);
    }
    await _loadData();
  }

  bool get _hasAiQuota {
    if (_quota == null) return false;
    if (_quota!['is_unlimited'] == true) return true;
    return ((_quota!['remaining'] ?? 0) as int) > 0;
  }

  Future<void> _attachImage() async {
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
      );
      if (picked == null) return;
      final lower = picked.name.toLowerCase();
      if (!lower.endsWith('.png') &&
          !lower.endsWith('.jpg') &&
          !lower.endsWith('.jpeg') &&
          !lower.endsWith('.webp')) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Please pick a PNG, JPG, or WebP image.'),
            ),
          );
        }
        return;
      }
      final bytes = await picked.readAsBytes();
      if (mounted) {
        setState(() {
          _attachedImage = bytes;
          if (!_hasAiQuota && _captionMode == _CaptionMode.aiWrites) {
            _captionMode = _CaptionMode.userWrites;
          }
        });
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not access gallery. Check permissions and try again.',
            ),
          ),
        );
      }
    }
  }

  Future<void> _generateWithAi() async {
    if (_generating) return;
    final brief = _briefController.text.trim();
    if (brief.length < 2) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Type a brief first.')));
      return;
    }

    _cancelToken = CancelToken();
    setState(() {
      _generating = true;
      _loadingStage = 'Checking the facts...';
    });
    _stageTimer?.cancel();
    _stageTimer = Timer(const Duration(milliseconds: 1800), () {
      if (mounted && _generating) {
        setState(() => _loadingStage = 'Writing your caption...');
      }
    });

    try {
      final mode = _attachedImage != null ? 'caption_only' : 'full';
      final draft = await _api.generateDraft(
        brief: brief,
        mode: mode,
        template: _attachedImage == null ? _customTemplate : null,
        toneOverride: _attachedImage == null ? _customTone : null,
        cancelToken: _cancelToken,
      );

      // Attach user's raw image (never sent to LLM, never altered)
      if (_attachedImage != null) {
        draft['user_image_bytes'] = _attachedImage;
        draft['case_type'] = 'B';
      } else {
        draft['case_type'] = 'A';
      }

      if (!mounted) return;
      await _openDraft(draft);
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) return;
      if (e.response?.statusCode == 429 && mounted) {
        _showQuotaSheet();
      } else if (mounted) {
        _showAiFailureSheet(brief);
      }
    } catch (_) {
      if (mounted) _showAiFailureSheet(brief);
    } finally {
      _stageTimer?.cancel();
      if (mounted) setState(() => _generating = false);
    }
  }

  void _showAiGeneratePopup() {
    final brief = _briefController.text.trim();
    if (brief.length < 2) return;
    final c = context.pkColors;

    int popupStep =
        0; // 0 = format, 1 = template/gallery, 2 = Choose image 1 or 2
    int? selectedTemplateId;
    String chosenTemplate = _customTemplate ?? 'news';
    bool loadingTemplates = true;
    List<Map<String, dynamic>> templates = [];
    bool loadingOptions = false;
    Map<String, dynamic>? generatedDraft;
    String? errorMsg;
    bool didFetchTemplates = false;

    showPkDialog(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          if (!didFetchTemplates) {
            didFetchTemplates = true;
            _api
                .getTemplates()
                .then((list) {
                  if (ctx.mounted) {
                    setDialogState(() {
                      templates = list;
                      if (list.isNotEmpty) {
                        selectedTemplateId ??= list.first['id'] as int?;
                        chosenTemplate = (list.first['base_layout'] ?? 'news')
                            .toString();
                      }
                      loadingTemplates = false;
                    });
                  }
                })
                .catchError((_) {
                  if (ctx.mounted) {
                    setDialogState(() {
                      templates = [
                        {
                          'id': -1,
                          'name': 'News',
                          'base_layout': 'news',
                          'background': '#1E1F20',
                          'accent': '#6C8EEF',
                        },
                        {
                          'id': -2,
                          'name': 'Spotlight',
                          'base_layout': 'center',
                          'background': '#131314',
                          'accent': '#6C8EEF',
                        },
                        {
                          'id': -3,
                          'name': 'Split',
                          'base_layout': 'split',
                          'background': '#1E1F20',
                          'accent': '#FBBF24',
                        },
                        {
                          'id': -4,
                          'name': 'Full Image',
                          'base_layout': 'overlay',
                          'background': '#131314',
                          'accent': '#F87171',
                        },
                        {
                          'id': -5,
                          'name': 'Promo Card',
                          'base_layout': 'offer',
                          'background': '#1E1F20',
                          'accent': '#4ADE80',
                        },
                      ];
                      loadingTemplates = false;
                    });
                  }
                });
          }

          Future<void> runTwoOptions() async {
            setDialogState(() {
              loadingOptions = true;
              errorMsg = null;
            });
            try {
              final draft = await _api.generateDraft(
                brief: brief,
                mode: 'full',
                template: chosenTemplate,
                templateId:
                    (selectedTemplateId != null && selectedTemplateId! > 0)
                    ? selectedTemplateId
                    : null,
                toneOverride: _customTone,
              );
              setDialogState(() {
                generatedDraft = draft;
                popupStep = 2;
                loadingOptions = false;
              });
            } on DioException catch (e) {
              setDialogState(() {
                loadingOptions = false;
                errorMsg = e.response?.statusCode == 429
                    ? 'Daily AI limit reached.'
                    : 'Could not generate options. Try again.';
              });
            } catch (_) {
              setDialogState(() {
                loadingOptions = false;
                errorMsg = 'Could not generate options. Try again.';
              });
            }
          }

          return Dialog(
            backgroundColor: c.surface,
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 20,
              vertical: 24,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(PkRadius.sheet),
              side: BorderSide(color: c.borderSubtle),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(PkSpacing.lg),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (popupStep > 0 && !loadingOptions)
                          IconButton(
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                            icon: const Icon(Icons.arrow_back_rounded),
                            onPressed: () => setDialogState(
                              () => popupStep = popupStep == 2 ? 1 : 0,
                            ),
                          ),
                        if (popupStep > 0) const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            popupStep == 0
                                ? 'How do you want to post?'
                                : popupStep == 1
                                ? 'Choose template or photo'
                                : 'Choose image 1 or 2',
                            style: context.pkText.titleLarge,
                          ),
                        ),
                        IconButton(
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          icon: Icon(
                            Icons.close_rounded,
                            color: c.textSecondary,
                          ),
                          onPressed: loadingOptions
                              ? null
                              : () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                    const SizedBox(height: PkSpacing.md),

                    if (popupStep == 0) ...[
                      PkCard(
                        padding: const EdgeInsets.all(PkSpacing.md),
                        onTap: () => setDialogState(() => popupStep = 1),
                        child: Row(
                          children: [
                            Icon(Icons.image_outlined, color: c.accent),
                            const SizedBox(width: PkSpacing.sm),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'With Image',
                                    style: context.pkText.titleSmall,
                                  ),
                                  Text(
                                    'Pick a template for 2 AI designs, or upload from gallery',
                                    style: context.pkText.bodySmall?.copyWith(
                                      color: c.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(Icons.chevron_right_rounded),
                          ],
                        ),
                      ),
                      const SizedBox(height: PkSpacing.sm),
                      PkCard(
                        padding: const EdgeInsets.all(PkSpacing.md),
                        onTap: () async {
                          Navigator.pop(ctx);
                          setState(() => _generating = true);
                          try {
                            final draft = await _api.generateDraft(
                              brief: brief,
                              mode: 'caption_only',
                            );
                            draft['case_type'] = 'E';
                            if (mounted) {
                              await _openDraft(draft);
                            }
                          } catch (_) {
                            if (mounted) _showAiFailureSheet(brief);
                          } finally {
                            if (mounted) setState(() => _generating = false);
                          }
                        },
                        child: Row(
                          children: [
                            Icon(Icons.notes_rounded, color: c.textSecondary),
                            const SizedBox(width: PkSpacing.sm),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Without Image',
                                    style: context.pkText.titleSmall,
                                  ),
                                  Text(
                                    'Text-only post with AI caption',
                                    style: context.pkText.bodySmall?.copyWith(
                                      color: c.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(Icons.chevron_right_rounded),
                          ],
                        ),
                      ),
                    ] else if (popupStep == 1) ...[
                      Text(
                        'Swipe to choose a template',
                        style: context.pkText.labelLarge,
                      ),
                      const SizedBox(height: PkSpacing.xs),
                      if (loadingTemplates)
                        const SizedBox(
                          height: 136,
                          child: Center(child: CircularProgressIndicator()),
                        )
                      else
                        SizedBox(
                          height: 148,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: templates.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: 10),
                            itemBuilder: (_, i) {
                              final t = templates[i];
                              final tid = t['id'] as int?;
                              final layout = (t['base_layout'] ?? 'news')
                                  .toString();
                              final selected = selectedTemplateId != null
                                  ? tid == selectedTemplateId
                                  : chosenTemplate == layout;
                              final previewB64 = t['preview_image'] as String?;
                              final bg = BrandKitHelpers.parseHex(
                                (t['background'] ?? '#1E1F20').toString(),
                                fallback: c.surfaceRaised,
                              );
                              final acc = BrandKitHelpers.parseHex(
                                (t['accent'] ?? '#6C8EEF').toString(),
                                fallback: c.accent,
                              );

                              return GestureDetector(
                                onTap: loadingOptions
                                    ? null
                                    : () => setDialogState(() {
                                        selectedTemplateId = tid;
                                        chosenTemplate = layout;
                                      }),
                                child: Container(
                                  width: 112,
                                  decoration: BoxDecoration(
                                    color: c.surfaceRaised,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: selected
                                          ? c.accent
                                          : c.borderSubtle,
                                      width: selected ? 2 : 1,
                                    ),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child:
                                            previewB64 != null &&
                                                previewB64.isNotEmpty
                                            ? Image.memory(
                                                base64Decode(previewB64),
                                                width: double.infinity,
                                                fit: BoxFit.cover,
                                              )
                                            : _MiniTemplateThumb(
                                                layout: layout,
                                                bg: bg,
                                                accent: acc,
                                              ),
                                      ),
                                      Padding(
                                        padding: const EdgeInsets.all(8),
                                        child: Text(
                                          (t['name'] ?? layout).toString(),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: context.pkText.labelSmall
                                              ?.copyWith(
                                                fontWeight: FontWeight.w700,
                                                color: selected
                                                    ? c.accent
                                                    : c.textPrimary,
                                              ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      if (errorMsg != null) ...[
                        const SizedBox(height: PkSpacing.sm),
                        Text(
                          errorMsg!,
                          style: TextStyle(color: c.danger, fontSize: 13),
                        ),
                      ],
                      const SizedBox(height: PkSpacing.md),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: loadingOptions ? null : runTwoOptions,
                          icon: loadingOptions
                              ? SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: c.onAccent,
                                  ),
                                )
                              : const Icon(Icons.auto_awesome_rounded),
                          label: Text(
                            loadingOptions
                                ? 'Generating 2 images...'
                                : 'Generate 2 AI options',
                          ),
                        ),
                      ),
                      const SizedBox(height: PkSpacing.xs),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: loadingOptions
                              ? null
                              : () async {
                                  Navigator.pop(ctx);
                                  await _attachImage();
                                  if (_attachedImage != null && mounted) {
                                    _generateWithAi();
                                  }
                                },
                          icon: const Icon(Icons.photo_library_outlined),
                          label: const Text('Upload own image from gallery'),
                        ),
                      ),
                    ] else ...[
                      // Step 2: Choose image 1 or 2
                      Builder(
                        builder: (_) {
                          final opts = List<Map<String, dynamic>>.from(
                            (generatedDraft?['image_options'] as List? ?? [])
                                .map((e) => Map<String, dynamic>.from(e)),
                          );
                          return Row(
                            children: opts.map((opt) {
                              final b64 = opt['image_base64'] as String? ?? '';
                              final idx = (opt['id'] as int? ?? 0) + 1;
                              return Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                  ),
                                  child: GestureDetector(
                                    onTap: () async {
                                      final selectedDraft =
                                          Map<String, dynamic>.from(
                                            generatedDraft!,
                                          );
                                      selectedDraft['image_base64'] = b64;
                                      selectedDraft['stock_photo_url'] =
                                          opt['stock_photo_url'];
                                      selectedDraft['case_type'] = 'A';
                                      final pid =
                                          selectedDraft['post_id'] as int?;
                                      if (pid != null && b64.isNotEmpty) {
                                        _api
                                            .updatePostImage(pid, b64)
                                            .catchError((_) {});
                                      }
                                      Navigator.pop(ctx);
                                      await _openDraft(selectedDraft);
                                    },
                                    child: Column(
                                      children: [
                                        ClipRRect(
                                          borderRadius: BorderRadius.circular(
                                            14,
                                          ),
                                          child: Image.memory(
                                            base64Decode(b64),
                                            fit: BoxFit.cover,
                                          ),
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          'Image $idx',
                                          style: context.pkText.labelLarge
                                              ?.copyWith(color: c.accent),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          );
                        },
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

  void _openWithoutAi() {
    final text = _briefController.text.trim();
    final hasImage = _attachedImage != null;

    if (!hasImage && text.isEmpty) return;

    final String caseType;
    final String caption;
    if (hasImage && _captionMode == _CaptionMode.noCaption) {
      caseType = 'D';
      caption = '';
    } else if (hasImage) {
      caseType = 'C';
      caption = text;
    } else {
      caseType = 'E';
      caption = text;
    }

    _openDraft({
      'case_type': caseType,
      'mode': 'no_ai',
      'template': _customTemplate ?? 'news',
      'copy': {
        'title': caption.split('\n').first,
        'description': '',
        'caption': caption,
        'cta': '',
      },
      if (hasImage) 'user_image_bytes': _attachedImage,
      'facts_check': 'not_needed',
      'sources': const [],
    });
  }

  void _showAiFailureSheet(String brief) {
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
            Text(
              'AI took too long or failed',
              style: context.pkText.titleLarge,
            ),
            const SizedBox(height: PkSpacing.xs),
            Text(
              'Your text and photo are still safe. Try again or continue without AI.',
              style: context.pkText.bodyMedium?.copyWith(
                color: c.textSecondary,
              ),
            ),
            const SizedBox(height: PkSpacing.md),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _openWithoutAi();
                    },
                    child: const Text('Post without AI'),
                  ),
                ),
                const SizedBox(width: PkSpacing.sm),
                Expanded(
                  child: FilledButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _generateWithAi();
                    },
                    child: const Text('Try again'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showCustomizeSheet() {
    final c = context.pkColors;
    final templates = ['news', 'center', 'split', 'overlay', 'offer'];
    final tones = ['Friendly', 'Professional', 'Casual', 'Hype', 'Luxury'];
    showPkModalBottomSheet(
      context: context,
      useSafeArea: true,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(PkRadius.sheet),
        ),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: const EdgeInsets.all(PkSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Customize (optional)', style: context.pkText.titleLarge),
              const SizedBox(height: PkSpacing.md),
              Text('Template', style: context.pkText.labelLarge),
              const SizedBox(height: PkSpacing.xs),
              Wrap(
                spacing: 8,
                children: templates.map((t) {
                  return ChoiceChip(
                    label: Text(t[0].toUpperCase() + t.substring(1)),
                    selected: _customTemplate == t,
                    onSelected: (v) {
                      setSheetState(() => _customTemplate = v ? t : null);
                      setState(() {});
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: PkSpacing.md),
              Text('Tone', style: context.pkText.labelLarge),
              const SizedBox(height: PkSpacing.xs),
              Wrap(
                spacing: 8,
                children: tones.map((t) {
                  return ChoiceChip(
                    label: Text(t),
                    selected: _customTone == t,
                    onSelected: (v) {
                      setSheetState(() => _customTone = v ? t : null);
                      setState(() {});
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: PkSpacing.lg),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Done'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showQuotaSheet() {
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
            Text('Daily AI limit reached', style: context.pkText.titleLarge),
            const SizedBox(height: PkSpacing.xs),
            Text(
              'You can still post your own photos and captions for free, or design from a template.',
              style: context.pkText.bodyMedium?.copyWith(
                color: c.textSecondary,
              ),
            ),
            const SizedBox(height: PkSpacing.md),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Got it'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _quotaLabel() {
    if (_quota == null) return '';
    if (_quota!['is_unlimited'] == true) return 'Pro • Unlimited';
    final left = _quota!['remaining'] ?? 0;
    return '$left AI ${left == 1 ? 'post' : 'posts'} left';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pkColors;
    final user = Supabase.instance.client.auth.currentUser;
    final rawName = (user?.userMetadata?['full_name'] ?? 'Creator').toString();
    final firstName = rawName.split(' ').first;
    final unread = ref.watch(unreadInboxCountProvider);

    final hasImage = _attachedImage != null;
    final hasText = _briefController.text.trim().isNotEmpty;
    final showTextBox = !hasImage || _captionMode != _CaptionMode.noCaption;

    final String hint = !hasImage
        ? 'Write a brief or your own caption...'
        : _captionMode == _CaptionMode.aiWrites
        ? 'Tell me who or what is in this photo and what to say...'
        : 'Write your caption...';

    final dur = MediaQuery.of(context).disableAnimations
        ? Duration.zero
        : const Duration(milliseconds: 220);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: _loadData,
          color: c.accent,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: ListView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: EdgeInsets.fromLTRB(
                  PkSpacing.md,
                  PkSpacing.md,
                  PkSpacing.md,
                  pkNavBarBottomClearance(context),
                ),
                children: [
                  // Header
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Hey, $firstName',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.pkText.headlineLarge,
                        ),
                      ),
                      const SizedBox(width: PkSpacing.xs),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: PkSpacing.sm,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: c.accentMuted,
                          borderRadius: BorderRadius.circular(PkRadius.pill),
                        ),
                        child: _quota == null
                            ? const SizedBox(
                                width: 92,
                                child: PkShimmerBox(
                                  height: 14,
                                  borderRadius: 7,
                                ),
                              )
                            : Text(
                                _quotaLabel(),
                                style: context.pkText.labelMedium?.copyWith(
                                  color: c.accent,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                      ),
                      const SizedBox(width: PkSpacing.xs),
                      IconButton(
                        onPressed: () => context.push('/inbox'),
                        tooltip: 'Comments & Inbox',
                        icon: Badge(
                          isLabelVisible: unread > 0,
                          label: Text('$unread'),
                          child: Icon(
                            Icons.chat_bubble_outline_rounded,
                            color: c.textPrimary,
                            size: 22,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: PkSpacing.lg),

                  if (_showBrandReminder) ...[
                    PkCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: PkSpacing.md,
                        vertical: PkSpacing.sm,
                      ),
                      child: InkWell(
                        onTap: () async {
                          await context.push('/onboarding/brand');
                          if (mounted) await _loadData();
                        },
                        child: Row(
                          children: [
                            Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: c.accentMuted,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                Icons.palette_outlined,
                                color: c.accent,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: PkSpacing.sm),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Complete your brand kit',
                                    style: context.pkText.titleSmall,
                                  ),
                                  Text(
                                    'Add your logo, color & caption style',
                                    style: context.pkText.bodySmall?.copyWith(
                                      color: c.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: Icon(
                                Icons.close_rounded,
                                size: 18,
                                color: c.textSecondary,
                              ),
                              onPressed: () async {
                                await BrandKitHelpers.setReminderDismissed(
                                  true,
                                );
                                if (mounted) {
                                  setState(() => _showBrandReminder = false);
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: PkSpacing.md),
                  ],

                  // ─── One-Box Composer Card ──────────────
                  PkCard(
                    padding: const EdgeInsets.all(PkSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'What do you want to post?',
                              style: context.pkText.titleMedium,
                            ),
                            if (!hasImage)
                              TextButton(
                                onPressed: _showCustomizeSheet,
                                child: Text(
                                  _customTemplate != null || _customTone != null
                                      ? 'Customized'
                                      : 'Customize',
                                  style: context.pkText.labelMedium?.copyWith(
                                    color: c.textSecondary,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: PkSpacing.sm),

                        // Unified input box with + attach & thumbnail
                        Container(
                          decoration: BoxDecoration(
                            color: c.surfaceRaised,
                            borderRadius: BorderRadius.circular(PkRadius.input),
                            border: Border.all(color: c.borderSubtle),
                          ),
                          padding: const EdgeInsets.all(PkSpacing.sm),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              AnimatedSize(
                                duration: dur,
                                child: hasImage
                                    ? Padding(
                                        padding: const EdgeInsets.only(
                                          bottom: PkSpacing.xs,
                                        ),
                                        child: Stack(
                                          clipBehavior: Clip.none,
                                          children: [
                                            ClipRRect(
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                              child: Image.memory(
                                                _attachedImage!,
                                                width: 72,
                                                height: 72,
                                                fit: BoxFit.cover,
                                              ),
                                            ),
                                            Positioned(
                                              right: -6,
                                              top: -6,
                                              child: GestureDetector(
                                                onTap: () => setState(
                                                  () => _attachedImage = null,
                                                ),
                                                child: CircleAvatar(
                                                  radius: 11,
                                                  backgroundColor: c.danger,
                                                  child: const Icon(
                                                    Icons.close,
                                                    size: 13,
                                                    color: Colors.white,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      )
                                    : const SizedBox.shrink(),
                              ),
                              if (showTextBox)
                                TextField(
                                  controller: _briefController,
                                  focusNode: _focusNode,
                                  maxLines: 3,
                                  minLines: 2,
                                  style: context.pkText.bodyMedium,
                                  decoration: InputDecoration(
                                    hintText: hint,
                                    border: InputBorder.none,
                                    enabledBorder: InputBorder.none,
                                    focusedBorder: InputBorder.none,
                                    filled: false,
                                    contentPadding: EdgeInsets.zero,
                                  ),
                                ),
                              Row(
                                children: [
                                  IconButton(
                                    onPressed: _attachImage,
                                    tooltip: 'Attach image',
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(
                                      minWidth: 32,
                                      minHeight: 32,
                                    ),
                                    icon: Icon(
                                      Icons.add_photo_alternate_outlined,
                                      color: c.textSecondary,
                                      size: 20,
                                    ),
                                  ),
                                  if (hasImage)
                                    Text(
                                      'Image attached',
                                      style: context.pkText.labelSmall
                                          ?.copyWith(color: c.textSecondary),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),

                        // Caption selector chips when image is attached
                        AnimatedSize(
                          duration: dur,
                          child: hasImage
                              ? Padding(
                                  padding: const EdgeInsets.only(
                                    top: PkSpacing.sm,
                                  ),
                                  child: Wrap(
                                    spacing: 8,
                                    children: [
                                      ChoiceChip(
                                        label: const Text('AI writes it'),
                                        selected:
                                            _captionMode ==
                                            _CaptionMode.aiWrites,
                                        onSelected: _hasAiQuota
                                            ? (_) => setState(
                                                () => _captionMode =
                                                    _CaptionMode.aiWrites,
                                              )
                                            : null,
                                      ),
                                      ChoiceChip(
                                        label: const Text("I'll write it"),
                                        selected:
                                            _captionMode ==
                                            _CaptionMode.userWrites,
                                        onSelected: (_) => setState(
                                          () => _captionMode =
                                              _CaptionMode.userWrites,
                                        ),
                                      ),
                                      ChoiceChip(
                                        label: const Text('No caption'),
                                        selected:
                                            _captionMode ==
                                            _CaptionMode.noCaption,
                                        onSelected: (_) => setState(
                                          () => _captionMode =
                                              _CaptionMode.noCaption,
                                        ),
                                      ),
                                    ],
                                  ),
                                )
                              : const SizedBox.shrink(),
                        ),
                        const SizedBox(height: PkSpacing.md),

                        // Loading stage or primary buttons
                        if (_generating)
                          Container(
                            padding: const EdgeInsets.all(PkSpacing.sm),
                            decoration: BoxDecoration(
                              color: c.surfaceRaised,
                              borderRadius: BorderRadius.circular(
                                PkRadius.input,
                              ),
                            ),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: c.accent,
                                  ),
                                ),
                                const SizedBox(width: PkSpacing.sm),
                                Expanded(
                                  child: AnimatedSwitcher(
                                    duration: dur,
                                    child: Text(
                                      _loadingStage,
                                      key: ValueKey(_loadingStage),
                                      style: context.pkText.bodyMedium,
                                    ),
                                  ),
                                ),
                                TextButton(
                                  onPressed: () {
                                    _cancelToken?.cancel();
                                    setState(() => _generating = false);
                                  },
                                  child: const Text('Cancel'),
                                ),
                              ],
                            ),
                          )
                        else if (!hasImage) ...[
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              icon: const Icon(Icons.auto_awesome_rounded),
                              label: const Text('Generate with AI'),
                              onPressed: (hasText && _hasAiQuota)
                                  ? _showAiGeneratePopup
                                  : null,
                            ),
                          ),
                          const SizedBox(height: PkSpacing.xs),
                          Center(
                            child: TextButton(
                              onPressed: hasText ? _openWithoutAi : null,
                              child: Text(
                                _hasAiQuota
                                    ? 'Post without AI'
                                    : 'Daily AI limit reached — Post without AI',
                                style: context.pkText.labelMedium?.copyWith(
                                  color: hasText ? c.accent : c.textSecondary,
                                ),
                              ),
                            ),
                          ),
                        ] else ...[
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              icon: Icon(
                                _captionMode == _CaptionMode.aiWrites
                                    ? Icons.auto_awesome_rounded
                                    : Icons.arrow_forward_rounded,
                              ),
                              label: Text(
                                _captionMode == _CaptionMode.aiWrites
                                    ? 'Generate caption'
                                    : 'Continue',
                              ),
                              onPressed: _captionMode == _CaptionMode.aiWrites
                                  ? ((hasText && _hasAiQuota)
                                        ? _generateWithAi
                                        : null)
                                  : _openWithoutAi,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: PkSpacing.lg),

                  // Recent Posts or Examples
                  if (_loadingFeed)
                    const PkListSkeleton()
                  else if (_feedError != null)
                    PkErrorView.fromError(_feedError!, onRetry: _loadData)
                  else if (_recentPosts.isEmpty) ...[
                    Text(
                      'Try an example',
                      style: context.pkText.labelLarge?.copyWith(
                        color: c.textSecondary,
                      ),
                    ),
                    const SizedBox(height: PkSpacing.sm),
                    ..._examples.map(
                      (ex) => Padding(
                        padding: const EdgeInsets.only(bottom: PkSpacing.xs),
                        child: PkCard(
                          padding: const EdgeInsets.all(PkSpacing.md),
                          onTap: () {
                            _briefController.text = ex;
                            _focusNode.requestFocus();
                          },
                          child: Row(
                            children: [
                              Icon(
                                Icons.auto_awesome_rounded,
                                size: 18,
                                color: c.accent,
                              ),
                              const SizedBox(width: PkSpacing.sm),
                              Expanded(
                                child: Text(
                                  ex,
                                  style: context.pkText.bodyMedium,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ] else ...[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Recent posts', style: context.pkText.titleMedium),
                        TextButton(
                          onPressed: () => context.push('/posts'),
                          child: Text(
                            'See all',
                            style: TextStyle(color: c.accent),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: PkSpacing.xs),
                    ..._recentPosts.asMap().entries.map(
                      (entry) => RecentPostCard(
                        post: Post.fromJson(entry.value),
                        index: entry.key,
                        onRetryMetrics: _loadData,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniTemplateThumb extends StatelessWidget {
  final String layout;
  final Color bg;
  final Color accent;

  const _MiniTemplateThumb({
    required this.layout,
    required this.bg,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: bg,
      padding: const EdgeInsets.all(8),
      child: layout == 'split'
          ? Row(
              children: [
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(height: 6, width: 32, color: Colors.white70),
                      const SizedBox(height: 4),
                      Container(height: 5, width: 22, color: accent),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                ),
              ],
            )
          : layout == 'overlay'
          ? Container(
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(6),
              ),
              alignment: Alignment.bottomLeft,
              padding: const EdgeInsets.all(6),
              child: Container(height: 6, width: 42, color: accent),
            )
          : Column(
              crossAxisAlignment: layout == 'center'
                  ? CrossAxisAlignment.center
                  : CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Container(height: 5, width: 54, color: Colors.white70),
                const SizedBox(height: 4),
                Container(
                  height: 6,
                  width: 28,
                  decoration: BoxDecoration(
                    color: accent,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ],
            ),
    );
  }
}
