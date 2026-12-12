import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import '../../app/theme.dart';
import '../../services/api_client.dart';
import '../../shared/widgets/pk_color_picker.dart';
import 'brand_kit_helpers.dart';

class BrandSettingsScreen extends StatefulWidget {
  const BrandSettingsScreen({super.key});

  @override
  State<BrandSettingsScreen> createState() => _BrandSettingsScreenState();
}

class _BrandSettingsScreenState extends State<BrandSettingsScreen> {
  final _api = ApiClient();

  bool _loading = true;
  bool _saving = false;
  bool _uploadingLogo = false;
  bool _dirty = false;
  String? _logoError;

  final _nameCtrl = TextEditingController();
  final _otherCategoryCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  String _category = 'Shop';

  Uint8List? _logoBytes;
  String? _dominantColor;
  String _brandColor = '#6C8EEF';
  final _hexCtrl = TextEditingController(text: '#6C8EEF');

  final List<String> _tones = ['Friendly'];
  String _captionLength = 'Medium';
  String _emojiLevel = 'A few';
  String _language = 'English';

  final _phoneCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _hoursCtrl = TextEditingController();
  final _hashtagsCtrl = TextEditingController();
  final _ctaCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final resp = await _api.getBrand();
      final b = resp['branding'] as Map<String, dynamic>?;
      if (b != null && mounted) {
        _applyBrandMap(b);
      } else {
        final (draft, _) = await BrandKitHelpers.loadDraftProgress();
        if (draft != null && mounted) _applyBrandMap(draft);
      }
    } catch (_) {
      final (draft, _) = await BrandKitHelpers.loadDraftProgress();
      if (draft != null && mounted) _applyBrandMap(draft);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _applyBrandMap(Map<String, dynamic> b) {
    _nameCtrl.text = (b['business_name'] ?? '').toString();
    final cat = (b['category'] ?? 'Shop').toString();
    if (BrandKitConstants.categories.contains(cat)) {
      _category = cat;
    } else if (cat.isNotEmpty) {
      _category = 'Other';
      _otherCategoryCtrl.text = cat;
    }
    _descCtrl.text = (b['description'] ?? '').toString();
    _brandColor = (b['accent'] ?? '#6C8EEF').toString();
    _hexCtrl.text = _brandColor;
    _dominantColor = b['dominant_color']?.toString();

    final logoB64 = b['logo_base64']?.toString();
    if (logoB64 != null && logoB64.isNotEmpty) {
      try {
        _logoBytes = base64Decode(logoB64);
      } catch (_) {}
    }

    if (b['tones'] is List && (b['tones'] as List).isNotEmpty) {
      _tones
        ..clear()
        ..addAll((b['tones'] as List).map((e) => e.toString()).take(2));
    }
    _captionLength = (b['caption_length'] ?? 'Medium').toString();
    _emojiLevel = (b['emoji_level'] ?? 'A few').toString();
    _language = (b['language'] ?? 'English').toString();
    _phoneCtrl.text = (b['phone'] ?? '').toString();
    _addressCtrl.text = (b['address'] ?? '').toString();
    _hoursCtrl.text = (b['hours'] ?? '').toString();
    _hashtagsCtrl.text = (b['default_hashtags'] ?? '').toString();
    _ctaCtrl.text = (b['default_cta'] ?? '').toString();
  }

  void _markDirty() {
    if (!_dirty) setState(() => _dirty = true);
  }

  Future<void> _pickLogo() async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1024,
      maxHeight: 1024,
      imageQuality: 85,
    );
    if (picked == null) return;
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
        setState(() => _logoError = 'Logo upload failed. Tap to retry.');
      }
    } finally {
      if (mounted) setState(() => _uploadingLogo = false);
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    if (_nameCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Business or page name is required.')),
      );
      return;
    }
    if (!BrandKitHelpers.isValidHex(_hexCtrl.text)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a valid 6-digit hex color.')),
      );
      return;
    }
    if (!BrandKitHelpers.isValidPhone(_phoneCtrl.text)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a valid phone number.')),
      );
      return;
    }

    setState(() => _saving = true);
    final effectiveCategory = _category == 'Other'
        ? (_otherCategoryCtrl.text.trim().isEmpty
              ? 'Other'
              : _otherCategoryCtrl.text.trim())
        : _category;

    final payload = {
      'business_name': _nameCtrl.text.trim(),
      'category': effectiveCategory,
      'description': _descCtrl.text.trim(),
      'accent': BrandKitHelpers.normalizeHex(_hexCtrl.text),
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
      'brand_kit_completed': true,
    };

    try {
      await _api.saveBrand(payload);
      await BrandKitHelpers.clearDraftProgress();
      if (!mounted) return;
      setState(() => _dirty = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Brand kit saved!')));
      context.pop();
    } catch (_) {
      await BrandKitHelpers.saveDraftProgress(payload, 3);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text(
              'Save failed — kept locally. Retry when online.',
            ),
            action: SnackBarAction(label: 'Retry', onPressed: _save),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<bool> _confirmDiscard() async {
    if (!_dirty) return true;
    final c = context.pkColors;
    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
        title: const Text('Discard unsaved changes?'),
        content: Text(
          'You have unsaved edits in your Brand Kit.',
          style: TextStyle(color: c.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep editing'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    return discard ?? false;
  }

  @override
  void dispose() {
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
    final swatches = [
      if (_dominantColor != null &&
          !BrandKitConstants.colorSwatches.contains(_dominantColor))
        _dominantColor!,
      ...BrandKitConstants.colorSwatches,
    ];
    final currentColor = BrandKitHelpers.parseHex(_brandColor);

    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final ok = await _confirmDiscard();
        if (ok && context.mounted) context.pop();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Brand kit'),
          actions: [
            TextButton(
              onPressed: _saving || _loading ? null : _save,
              child: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(
                      'Save',
                      style: TextStyle(
                        color: c.accent,
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
            ),
          ],
        ),
        body: SafeArea(
          child: _loading
              ? _buildSkeleton(context)
              : Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 680),
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(
                        PkSpacing.md,
                        PkSpacing.xs,
                        PkSpacing.md,
                        PkSpacing.xl,
                      ),
                      children: [
                        BrandPreviewCard(
                          businessName: _nameCtrl.text,
                          category: _category == 'Other'
                              ? _otherCategoryCtrl.text
                              : _category,
                          brandColor: currentColor,
                          logoBytes: _logoBytes,
                        ),
                        const SizedBox(height: PkSpacing.md),

                        _SectionCard(
                          title: 'Page info',
                          children: [
                            TextField(
                              controller: _nameCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Business or page name *',
                              ),
                              onChanged: (_) => _markDirty(),
                            ),
                            const SizedBox(height: PkSpacing.sm),
                            Wrap(
                              spacing: PkSpacing.xs,
                              runSpacing: PkSpacing.xs,
                              children: BrandKitConstants.categories.map((cat) {
                                return ChoiceChip(
                                  label: Text(cat),
                                  selected: _category == cat,
                                  onSelected: (_) {
                                    setState(() => _category = cat);
                                    _markDirty();
                                  },
                                );
                              }).toList(),
                            ),
                            if (_category == 'Other') ...[
                              const SizedBox(height: PkSpacing.sm),
                              TextField(
                                controller: _otherCategoryCtrl,
                                decoration: const InputDecoration(
                                  labelText: 'Custom category',
                                ),
                                onChanged: (_) => _markDirty(),
                              ),
                            ],
                            const SizedBox(height: PkSpacing.sm),
                            TextField(
                              controller: _descCtrl,
                              maxLength: 150,
                              maxLines: 3,
                              decoration: const InputDecoration(
                                labelText: 'Short description',
                              ),
                              onChanged: (_) => _markDirty(),
                            ),
                          ],
                        ),
                        const SizedBox(height: PkSpacing.md),

                        _SectionCard(
                          title: 'Look',
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 60,
                                  height: 60,
                                  decoration: BoxDecoration(
                                    color: c.surfaceRaised,
                                    borderRadius: BorderRadius.circular(
                                      PkRadius.card,
                                    ),
                                    border: Border.all(color: c.borderSubtle),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: _logoBytes != null
                                      ? Padding(
                                          padding: const EdgeInsets.all(6),
                                          child: Image.memory(
                                            _logoBytes!,
                                            fit: BoxFit.contain,
                                          ),
                                        )
                                      : Icon(
                                          Icons.add_photo_alternate_outlined,
                                          color: c.textSecondary,
                                        ),
                                ),
                                const SizedBox(width: PkSpacing.md),
                                Expanded(
                                  child: OutlinedButton(
                                    onPressed: _uploadingLogo
                                        ? null
                                        : _pickLogo,
                                    child: Text(
                                      _uploadingLogo
                                          ? 'Uploading...'
                                          : (_logoBytes == null
                                                ? 'Upload logo'
                                                : 'Change logo'),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (_logoError != null) ...[
                              const SizedBox(height: PkSpacing.xs),
                              Text(
                                _logoError!,
                                style: context.pkText.bodySmall?.copyWith(
                                  color: c.danger,
                                ),
                              ),
                            ],
                            const SizedBox(height: PkSpacing.md),
                            Text(
                              'Brand color',
                              style: context.pkText.bodySmall?.copyWith(
                                color: c.textSecondary,
                              ),
                            ),
                            const SizedBox(height: PkSpacing.xs),
                            PkColorSwatchRow(
                              selected: currentColor,
                              colors: swatches
                                  .map(BrandKitHelpers.parseHex)
                                  .toList(),
                              onSelected: (color) {
                                final hex = BrandKitHelpers.colorToHex(color);
                                setState(() {
                                  _brandColor = hex;
                                  _hexCtrl.text = hex;
                                });
                                _markDirty();
                              },
                            ),
                            const SizedBox(height: PkSpacing.sm),
                          ],
                        ),
                        const SizedBox(height: PkSpacing.md),

                        _SectionCard(
                          title: 'Caption style',
                          children: [
                            Text(
                              'Tone (pick 1–2)',
                              style: context.pkText.bodySmall?.copyWith(
                                color: c.textSecondary,
                              ),
                            ),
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
                                        if (_tones.length >= 2) {
                                          _tones.removeAt(0);
                                        }
                                        _tones.add(t);
                                      } else if (_tones.length > 1) {
                                        _tones.remove(t);
                                      }
                                    });
                                    _markDirty();
                                  },
                                );
                              }).toList(),
                            ),
                            const SizedBox(height: PkSpacing.md),
                            Text(
                              'Caption length',
                              style: context.pkText.bodySmall?.copyWith(
                                color: c.textSecondary,
                              ),
                            ),
                            const SizedBox(height: PkSpacing.xs),
                            Wrap(
                              spacing: PkSpacing.xs,
                              children: BrandKitConstants.captionLengths.map((
                                len,
                              ) {
                                return ChoiceChip(
                                  label: Text(len),
                                  selected: _captionLength == len,
                                  onSelected: (_) {
                                    setState(() => _captionLength = len);
                                    _markDirty();
                                  },
                                );
                              }).toList(),
                            ),
                            const SizedBox(height: PkSpacing.md),
                            Text(
                              'Emoji',
                              style: context.pkText.bodySmall?.copyWith(
                                color: c.textSecondary,
                              ),
                            ),
                            const SizedBox(height: PkSpacing.xs),
                            Wrap(
                              spacing: PkSpacing.xs,
                              children: BrandKitConstants.emojiLevels.map((em) {
                                return ChoiceChip(
                                  label: Text(em),
                                  selected: _emojiLevel == em,
                                  onSelected: (_) {
                                    setState(() => _emojiLevel = em);
                                    _markDirty();
                                  },
                                );
                              }).toList(),
                            ),
                            const SizedBox(height: PkSpacing.md),
                            Text(
                              'Language',
                              style: context.pkText.bodySmall?.copyWith(
                                color: c.textSecondary,
                              ),
                            ),
                            const SizedBox(height: PkSpacing.xs),
                            Wrap(
                              spacing: PkSpacing.xs,
                              runSpacing: PkSpacing.xs,
                              children: BrandKitConstants.languages.map((lang) {
                                return ChoiceChip(
                                  label: Text(lang),
                                  selected: _language == lang,
                                  onSelected: (_) {
                                    setState(() => _language = lang);
                                    _markDirty();
                                  },
                                );
                              }).toList(),
                            ),
                          ],
                        ),
                        const SizedBox(height: PkSpacing.md),

                        _SectionCard(
                          title: 'Details',
                          children: [
                            TextField(
                              controller: _phoneCtrl,
                              keyboardType: TextInputType.phone,
                              decoration: const InputDecoration(
                                labelText: 'Phone number',
                              ),
                              onChanged: (_) => _markDirty(),
                            ),
                            const SizedBox(height: PkSpacing.sm),
                            TextField(
                              controller: _addressCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Address',
                              ),
                              onChanged: (_) => _markDirty(),
                            ),
                            const SizedBox(height: PkSpacing.sm),
                            TextField(
                              controller: _hoursCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Opening hours',
                              ),
                              onChanged: (_) => _markDirty(),
                            ),
                            const SizedBox(height: PkSpacing.sm),
                            TextField(
                              controller: _hashtagsCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Default hashtags',
                              ),
                              onChanged: (_) => _markDirty(),
                            ),
                            const SizedBox(height: PkSpacing.sm),
                            TextField(
                              controller: _ctaCtrl,
                              maxLength: 45,
                              decoration: const InputDecoration(
                                labelText: 'Default call to action',
                              ),
                              onChanged: (_) => _markDirty(),
                            ),
                          ],
                        ),
                        const SizedBox(height: PkSpacing.lg),

                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: _saving ? null : _save,
                            child: const Text('Save brand kit'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
        ),
      ),
    );
  }

  Widget _buildSkeleton(BuildContext context) {
    final c = context.pkColors;
    return ListView(
      padding: const EdgeInsets.all(PkSpacing.md),
      children: List.generate(
        4,
        (_) => Container(
          height: 110,
          margin: const EdgeInsets.only(bottom: PkSpacing.md),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(PkRadius.card),
            border: Border.all(color: c.borderSubtle),
          ),
        ),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final List<Widget> children;

  const _SectionCard({required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(PkSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: context.pkText.titleMedium),
            const SizedBox(height: PkSpacing.sm),
            ...children,
          ],
        ),
      ),
    );
  }
}
