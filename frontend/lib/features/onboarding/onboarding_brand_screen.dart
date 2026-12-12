import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import '../../app/theme.dart';
import '../../services/api_client.dart';
import '../../app/router.dart' show setOnboardingAllowed;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../brand/brand_kit_helpers.dart';
import '../../shared/widgets/pk_color_picker.dart';

class OnboardingBrandScreen extends StatefulWidget {
  const OnboardingBrandScreen({super.key});

  @override
  State<OnboardingBrandScreen> createState() => _OnboardingBrandScreenState();
}

class _OnboardingBrandScreenState extends State<OnboardingBrandScreen> {
  final _api = ApiClient();
  final _pageController = PageController();

  int _step = 0;
  bool _saving = false;
  bool _uploadingLogo = false;
  String? _logoError;
  bool _showSuccess = false;

  // Step 1
  final _nameCtrl = TextEditingController();
  final _otherCategoryCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  String _category = 'Shop';

  // Step 2
  Uint8List? _logoBytes;
  String? _dominantColor;
  String _brandColor = '#6C8EEF';
  final _hexCtrl = TextEditingController(text: '#6C8EEF');

  // Step 3
  final List<String> _tones = ['Friendly'];
  String _captionLength = 'Medium';
  String _emojiLevel = 'A few';

  // Step 4
  String _language = 'English';
  final _phoneCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _hoursCtrl = TextEditingController();
  final _hashtagsCtrl = TextEditingController();
  final _ctaCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _restoreProgress();
  }

  Future<void> _restoreProgress() async {
    final (draft, savedStep) = await BrandKitHelpers.loadDraftProgress();
    if (draft == null || !mounted) return;
    setState(() {
      _nameCtrl.text = (draft['business_name'] ?? '').toString();
      _category = (draft['category'] ?? 'Shop').toString();
      _otherCategoryCtrl.text = (draft['other_category'] ?? '').toString();
      _descCtrl.text = (draft['description'] ?? '').toString();
      _brandColor = (draft['accent'] ?? '#6C8EEF').toString();
      _hexCtrl.text = _brandColor;
      _dominantColor = draft['dominant_color']?.toString();
      if (draft['tones'] is List && (draft['tones'] as List).isNotEmpty) {
        _tones
          ..clear()
          ..addAll((draft['tones'] as List).map((e) => e.toString()).take(2));
      }
      _captionLength = (draft['caption_length'] ?? 'Medium').toString();
      _emojiLevel = (draft['emoji_level'] ?? 'A few').toString();
      _language = (draft['language'] ?? 'English').toString();
      _phoneCtrl.text = (draft['phone'] ?? '').toString();
      _addressCtrl.text = (draft['address'] ?? '').toString();
      _hoursCtrl.text = (draft['hours'] ?? '').toString();
      _hashtagsCtrl.text = (draft['default_hashtags'] ?? '').toString();
      _ctaCtrl.text = (draft['default_cta'] ?? '').toString();
      _step = savedStep.clamp(0, 3);
    });
    if (_step > 0 && _pageController.hasClients) {
      _pageController.jumpToPage(_step);
    }
  }

  Map<String, dynamic> _collectPayload({required bool completed}) {
    final effectiveCategory = _category == 'Other'
        ? (_otherCategoryCtrl.text.trim().isEmpty
              ? 'Other'
              : _otherCategoryCtrl.text.trim())
        : _category;
    return {
      'business_name': _nameCtrl.text.trim().isEmpty
          ? 'My Page'
          : _nameCtrl.text.trim(),
      'category': effectiveCategory,
      'other_category': _otherCategoryCtrl.text.trim(),
      'description': _descCtrl.text.trim(),
      'accent': BrandKitHelpers.isValidHex(_brandColor)
          ? BrandKitHelpers.normalizeHex(_brandColor)
          : '#6C8EEF',
      'dominant_color': _dominantColor,
      'background': '#131314',
      'foreground': '#E3E3E3',
      'font': 'modern',
      'tones': _tones.isEmpty ? ['Friendly'] : _tones,
      'tone': (_tones.isEmpty ? 'friendly' : _tones.first.toLowerCase()),
      'caption_length': _captionLength,
      'emoji_level': _emojiLevel,
      'language': _language,
      'phone': _phoneCtrl.text.trim(),
      'address': _addressCtrl.text.trim(),
      'hours': _hoursCtrl.text.trim(),
      'default_hashtags': _hashtagsCtrl.text.trim(),
      'default_cta': _ctaCtrl.text.trim(),
      'brand_kit_completed': completed,
    };
  }

  Future<void> _persistLocalDraft(int nextStep) async {
    await BrandKitHelpers.saveDraftProgress(
      _collectPayload(completed: false),
      nextStep,
    );
  }

  Duration _animDuration(BuildContext context) =>
      MediaQuery.of(context).disableAnimations
      ? Duration.zero
      : const Duration(milliseconds: 250);

  void _goToStep(int next) {
    setState(() => _step = next);
    _persistLocalDraft(next);
    _pageController.animateToPage(
      next,
      duration: _animDuration(context),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _pickAndUploadLogo() async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1024,
      maxHeight: 1024,
      imageQuality: 85,
    );
    if (picked == null) return;
    final name = picked.name.toLowerCase();
    if (!name.endsWith('.png') &&
        !name.endsWith('.jpg') &&
        !name.endsWith('.jpeg') &&
        !name.endsWith('.webp')) {
      setState(() => _logoError = 'Please choose a PNG or JPG image.');
      return;
    }

    final bytes = await picked.readAsBytes();
    setState(() {
      _logoBytes = bytes;
      _uploadingLogo = true;
      _logoError = null;
    });

    try {
      final res = await _api.uploadLogo(bytes);
      final dom = res['dominant_color']?.toString();
      if (mounted && dom != null && BrandKitHelpers.isValidHex(dom)) {
        setState(() => _dominantColor = dom);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _logoError = 'Logo upload failed. Tap Retry to try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _uploadingLogo = false);
    }
  }

  Future<void> _retryLogoUpload() async {
    if (_logoBytes == null) return;
    setState(() {
      _uploadingLogo = true;
      _logoError = null;
    });
    try {
      final res = await _api.uploadLogo(_logoBytes!);
      final dom = res['dominant_color']?.toString();
      if (mounted && dom != null && BrandKitHelpers.isValidHex(dom)) {
        setState(() => _dominantColor = dom);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _logoError = 'Still failing. Check connection and retry.',
        );
      }
    } finally {
      if (mounted) setState(() => _uploadingLogo = false);
    }
  }

  Future<void> _skip() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await _persistLocalDraft(_step);
      await _api.skipOnboarding();
      final userId = Supabase.instance.client.auth.currentUser?.id;
      if (userId != null) setOnboardingAllowed(userId, true);
      if (mounted) context.go('/');
    } catch (_) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not save your choice. Try again.'),
          ),
        );
      }
    }
  }

  Future<void> _finish() async {
    if (_saving) return;
    if (!BrandKitHelpers.isValidPhone(_phoneCtrl.text)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a valid phone number.')),
      );
      return;
    }
    setState(() => _saving = true);
    final payload = _collectPayload(completed: true);

    try {
      await _api.saveBrand(payload);
      await _api.completeOnboarding();
      final userId = Supabase.instance.client.auth.currentUser?.id;
      if (userId != null) setOnboardingAllowed(userId, true);
      await BrandKitHelpers.clearDraftProgress();
      if (!mounted) return;
      setState(() {
        _saving = false;
        _showSuccess = true;
      });
      await Future.delayed(
        MediaQuery.of(context).disableAnimations
            ? const Duration(milliseconds: 200)
            : const Duration(milliseconds: 900),
      );
      if (mounted) context.go('/');
    } catch (_) {
      await BrandKitHelpers.saveDraftProgress(payload, _step);
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text(
              'Could not save right now. Your progress is saved locally.',
            ),
            action: SnackBarAction(label: 'Retry', onPressed: _finish),
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    _nameCtrl.dispose();
    _otherCategoryCtrl.dispose();
    _descCtrl.dispose();
    _hexCtrl.dispose();
    _phoneCtrl.dispose();
    _addressCtrl.dispose();
    _hoursCtrl.dispose();
    _hashtagsCtrl.dispose();
    _ctaCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pkColors;

    if (_showSuccess) {
      return Scaffold(
        body: Center(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.7, end: 1.0),
            duration: _animDuration(context),
            curve: Curves.easeOutBack,
            builder: (_, scale, child) =>
                Transform.scale(scale: scale, child: child),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircleAvatar(
                  radius: 36,
                  backgroundColor: c.accentMuted,
                  child: Icon(Icons.check_rounded, size: 40, color: c.accent),
                ),
                const SizedBox(height: PkSpacing.md),
                Text('Brand kit ready!', style: context.pkText.headlineMedium),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        leading: _step > 0
            ? IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: () => _goToStep(_step - 1),
              )
            : null,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(4, (i) {
            final active = i == _step;
            return AnimatedContainer(
              duration: _animDuration(context),
              margin: const EdgeInsets.symmetric(horizontal: PkSpacing.xxs),
              width: active ? 24 : 8,
              height: 8,
              decoration: BoxDecoration(
                color: active ? c.accent : c.surfaceRaised,
                borderRadius: BorderRadius.circular(PkRadius.pill),
              ),
            );
          }),
        ),
        centerTitle: true,
        actions: [
          TextButton(
            onPressed: _saving ? null : _skip,
            child: Text(
              'Skip for now',
              style: TextStyle(color: c.textSecondary),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: PageView(
              controller: _pageController,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                _buildStep1(context),
                _buildStep2(context),
                _buildStep3(context),
                _buildStep4(context),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStep1(BuildContext context) {
    final c = context.pkColors;
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        PkSpacing.lg,
        PkSpacing.md,
        PkSpacing.lg,
        PkSpacing.lg,
      ),
      children: [
        Text('Tell us about your page', style: context.pkText.headlineLarge),
        const SizedBox(height: PkSpacing.xs),
        Text(
          'This helps us tailor posts to your business.',
          style: context.pkText.bodyMedium?.copyWith(color: c.textSecondary),
        ),
        const SizedBox(height: PkSpacing.lg),

        Text('Business or page name *', style: context.pkText.labelLarge),
        const SizedBox(height: PkSpacing.xs),
        TextField(
          controller: _nameCtrl,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(hintText: 'e.g. Urban Kicks'),
        ),
        const SizedBox(height: PkSpacing.lg),

        Text('Category', style: context.pkText.labelLarge),
        const SizedBox(height: PkSpacing.xs),
        Wrap(
          spacing: PkSpacing.xs,
          runSpacing: PkSpacing.xs,
          children: BrandKitConstants.categories.map((cat) {
            return ChoiceChip(
              label: Text(cat),
              selected: _category == cat,
              onSelected: (_) => setState(() => _category = cat),
            );
          }).toList(),
        ),
        if (_category == 'Other') ...[
          const SizedBox(height: PkSpacing.sm),
          TextField(
            controller: _otherCategoryCtrl,
            decoration: const InputDecoration(hintText: 'Enter your category'),
          ),
        ],
        const SizedBox(height: PkSpacing.lg),

        Text('Short description', style: context.pkText.labelLarge),
        const SizedBox(height: PkSpacing.xs),
        TextField(
          controller: _descCtrl,
          maxLength: 150,
          maxLines: 3,
          decoration: const InputDecoration(
            hintText: 'What do you sell or offer?',
          ),
        ),
        const SizedBox(height: PkSpacing.lg),

        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: () {
              if (_nameCtrl.text.trim().isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Please enter your business or page name.'),
                  ),
                );
                return;
              }
              _goToStep(1);
            },
            child: const Text('Next'),
          ),
        ),
      ],
    );
  }

  Widget _buildStep2(BuildContext context) {
    final c = context.pkColors;
    final swatches = [
      if (_dominantColor != null &&
          !BrandKitConstants.colorSwatches.contains(_dominantColor))
        _dominantColor!,
      ...BrandKitConstants.colorSwatches,
    ];
    final currentColor = BrandKitHelpers.parseHex(_brandColor);

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        PkSpacing.lg,
        PkSpacing.md,
        PkSpacing.lg,
        PkSpacing.lg,
      ),
      children: [
        Text('Your look', style: context.pkText.headlineLarge),
        const SizedBox(height: PkSpacing.xs),
        Text(
          'Optional — add a logo and pick your brand color.',
          style: context.pkText.bodyMedium?.copyWith(color: c.textSecondary),
        ),
        const SizedBox(height: PkSpacing.lg),

        BrandPreviewCard(
          businessName: _nameCtrl.text,
          category: _category == 'Other' ? _otherCategoryCtrl.text : _category,
          brandColor: currentColor,
          logoBytes: _logoBytes,
        ),
        const SizedBox(height: PkSpacing.lg),

        Text('Logo (PNG or JPG)', style: context.pkText.labelLarge),
        const SizedBox(height: PkSpacing.xs),
        Row(
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: c.surfaceRaised,
                borderRadius: BorderRadius.circular(PkRadius.card),
                border: Border.all(color: c.borderSubtle),
              ),
              clipBehavior: Clip.antiAlias,
              child: _logoBytes != null
                  ? Padding(
                      padding: const EdgeInsets.all(8),
                      child: Image.memory(_logoBytes!, fit: BoxFit.contain),
                    )
                  : Icon(
                      Icons.add_photo_alternate_outlined,
                      color: c.textSecondary,
                      size: 28,
                    ),
            ),
            const SizedBox(width: PkSpacing.md),
            Expanded(
              child: OutlinedButton(
                onPressed: _uploadingLogo ? null : _pickAndUploadLogo,
                child: Text(
                  _uploadingLogo
                      ? 'Uploading...'
                      : (_logoBytes == null ? 'Upload logo' : 'Change logo'),
                ),
              ),
            ),
          ],
        ),
        if (_logoError != null) ...[
          const SizedBox(height: PkSpacing.xs),
          Row(
            children: [
              Expanded(
                child: Text(
                  _logoError!,
                  style: context.pkText.bodySmall?.copyWith(color: c.danger),
                ),
              ),
              TextButton(
                onPressed: _retryLogoUpload,
                child: const Text('Retry'),
              ),
            ],
          ),
        ],
        const SizedBox(height: PkSpacing.lg),

        Text(
          _dominantColor != null
              ? 'Brand color (first swatch matched from your logo)'
              : 'Brand color',
          style: context.pkText.labelLarge,
        ),
        const SizedBox(height: PkSpacing.sm),
        PkColorSwatchRow(
          selected: currentColor,
          colors: swatches.map(BrandKitHelpers.parseHex).toList(),
          onSelected: (color) {
            final hex = BrandKitHelpers.colorToHex(color);
            setState(() {
              _brandColor = hex;
              _hexCtrl.text = hex;
            });
          },
        ),
        const SizedBox(height: PkSpacing.lg),

        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: () {
              if (!BrandKitHelpers.isValidHex(_brandColor)) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Enter a valid hex color like #6C8EEF.'),
                  ),
                );
                return;
              }
              _goToStep(2);
            },
            child: const Text('Next'),
          ),
        ),
      ],
    );
  }

  Widget _buildStep3(BuildContext context) {
    final c = context.pkColors;
    final sample = BrandKitHelpers.buildSampleCaption(
      tones: _tones,
      length: _captionLength,
      emojiLevel: _emojiLevel,
      businessName: _nameCtrl.text,
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        PkSpacing.lg,
        PkSpacing.md,
        PkSpacing.lg,
        PkSpacing.lg,
      ),
      children: [
        Text(
          'How should your captions sound?',
          style: context.pkText.headlineLarge,
        ),
        const SizedBox(height: PkSpacing.lg),

        Text('Tone (pick 1–2)', style: context.pkText.labelLarge),
        const SizedBox(height: PkSpacing.xs),
        Wrap(
          spacing: PkSpacing.xs,
          runSpacing: PkSpacing.xs,
          children: BrandKitConstants.tones.map((t) {
            return FilterChip(
              label: Text(t),
              selected: _tones.contains(t),
              onSelected: (val) {
                setState(() {
                  if (val) {
                    if (_tones.length >= 2) _tones.removeAt(0);
                    _tones.add(t);
                  } else if (_tones.length > 1) {
                    _tones.remove(t);
                  }
                });
              },
            );
          }).toList(),
        ),
        const SizedBox(height: PkSpacing.lg),

        Text('Caption length', style: context.pkText.labelLarge),
        const SizedBox(height: PkSpacing.xs),
        Wrap(
          spacing: PkSpacing.xs,
          children: BrandKitConstants.captionLengths.map((len) {
            return ChoiceChip(
              label: Text(len),
              selected: _captionLength == len,
              onSelected: (_) => setState(() => _captionLength = len),
            );
          }).toList(),
        ),
        const SizedBox(height: PkSpacing.md),

        Card(
          child: Padding(
            padding: const EdgeInsets.all(PkSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'LIVE SAMPLE',
                  style: context.pkText.labelMedium?.copyWith(color: c.accent),
                ),
                const SizedBox(height: PkSpacing.xs),
                AnimatedSwitcher(
                  duration: _animDuration(context),
                  child: Text(
                    sample,
                    key: ValueKey(sample),
                    style: context.pkText.bodyMedium,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: PkSpacing.lg),

        Text('Emoji', style: context.pkText.labelLarge),
        const SizedBox(height: PkSpacing.xs),
        Wrap(
          spacing: PkSpacing.xs,
          children: BrandKitConstants.emojiLevels.map((em) {
            return ChoiceChip(
              label: Text(em),
              selected: _emojiLevel == em,
              onSelected: (_) => setState(() => _emojiLevel = em),
            );
          }).toList(),
        ),
        const SizedBox(height: PkSpacing.lg),

        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: () => _goToStep(3),
            child: const Text('Next'),
          ),
        ),
      ],
    );
  }

  Widget _buildStep4(BuildContext context) {
    final c = context.pkColors;
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        PkSpacing.lg,
        PkSpacing.md,
        PkSpacing.lg,
        PkSpacing.lg,
      ),
      children: [
        Text('A few details', style: context.pkText.headlineLarge),
        const SizedBox(height: PkSpacing.xs),
        Text(
          'Choose your language and optional contact info.',
          style: context.pkText.bodyMedium?.copyWith(color: c.textSecondary),
        ),
        const SizedBox(height: PkSpacing.lg),

        Text('Language', style: context.pkText.labelLarge),
        const SizedBox(height: PkSpacing.xs),
        Wrap(
          spacing: PkSpacing.xs,
          runSpacing: PkSpacing.xs,
          children: BrandKitConstants.languages.map((lang) {
            return ChoiceChip(
              label: Text(lang),
              selected: _language == lang,
              onSelected: (_) => setState(() => _language = lang),
            );
          }).toList(),
        ),
        const SizedBox(height: PkSpacing.lg),

        Card(
          child: ExpansionTile(
            title: Text('More details', style: context.pkText.titleSmall),
            subtitle: Text(
              'Phone, address, hours, hashtags, CTA',
              style: context.pkText.bodySmall?.copyWith(color: c.textSecondary),
            ),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  PkSpacing.md,
                  PkSpacing.xxs,
                  PkSpacing.md,
                  PkSpacing.md,
                ),
                child: Column(
                  children: [
                    TextField(
                      controller: _phoneCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(
                        labelText: 'Phone number',
                      ),
                    ),
                    const SizedBox(height: PkSpacing.sm),
                    TextField(
                      controller: _addressCtrl,
                      decoration: const InputDecoration(labelText: 'Address'),
                    ),
                    const SizedBox(height: PkSpacing.sm),
                    TextField(
                      controller: _hoursCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Opening hours',
                      ),
                    ),
                    const SizedBox(height: PkSpacing.sm),
                    TextField(
                      controller: _hashtagsCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Default hashtags',
                        hintText: '#yourbrand #promo',
                      ),
                    ),
                    const SizedBox(height: PkSpacing.sm),
                    TextField(
                      controller: _ctaCtrl,
                      maxLength: 45,
                      decoration: const InputDecoration(
                        labelText: 'Default call to action',
                        hintText: 'Order now / Visit us',
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: PkSpacing.lg),

        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: _saving ? null : _finish,
            child: _saving
                ? SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: c.onAccent,
                    ),
                  )
                : const Text('Finish'),
          ),
        ),
      ],
    );
  }
}
