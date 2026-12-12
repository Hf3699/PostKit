import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../app/theme.dart';

class BrandKitConstants {
  static const categories = [
    'Restaurant',
    'Shop',
    'Clothing',
    'Sports/Football',
    'Salon',
    'Education',
    'Services',
    'Other',
  ];

  static const tones = [
    'Professional',
    'Friendly',
    'Casual',
    'Hype',
    'Funny',
    'Luxury',
    'Inspirational',
  ];

  static const captionLengths = ['Short', 'Medium', 'Long'];
  static const emojiLevels = ['None', 'A few', 'Lots'];
  static const languages = ['English', 'Urdu', 'Roman Urdu', 'Mixed'];

  static const colorSwatches = [
    '#6C8EEF',
    '#4ADE80',
    '#FBBF24',
    '#F87171',
    '#E3E3E3',
    '#9AA0A6',
  ];
}

class BrandKitHelpers {
  static const _draftKey = 'brand_kit_setup_draft';
  static const _stepKey = 'brand_kit_setup_step';
  static const _reminderDismissedKey = 'brand_kit_reminder_dismissed';

  static Color parseHex(
    String hex, {
    Color fallback = const Color(0xFF6C8EEF),
  }) {
    final clean = hex.trim().replaceFirst('#', '');
    if (!RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(clean)) return fallback;
    return Color(int.parse('0xFF$clean'));
  }

  static bool isValidHex(String hex) {
    final clean = hex.trim().replaceFirst('#', '');
    return RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(clean);
  }

  static String normalizeHex(String hex) {
    final clean = hex.trim().replaceFirst('#', '').toUpperCase();
    return '#$clean';
  }

  static String colorToHex(Color color) =>
      '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

  static bool isValidPhone(String phone) {
    final trimmed = phone.trim();
    if (trimmed.isEmpty) return true;
    return RegExp(r'^\+?[0-9\s\-()]{7,20}$').hasMatch(trimmed);
  }

  /// Generates a live sample caption reflecting tone, length, and emoji level.
  static String buildSampleCaption({
    required List<String> tones,
    required String length,
    required String emojiLevel,
    String businessName = 'Your Page',
  }) {
    final primaryTone = tones.isNotEmpty ? tones.first : 'Friendly';
    final name = businessName.trim().isEmpty
        ? 'Your Page'
        : businessName.trim();

    final String e1 = switch (emojiLevel) {
      'None' => '',
      'Lots' => ' ✨🔥🚀',
      _ => ' ✨',
    };
    final String e2 = switch (emojiLevel) {
      'None' => '',
      'Lots' => ' 💥👇💯',
      _ => ' 👇',
    };

    final String opener = switch (primaryTone) {
      'Professional' => 'Introducing our latest collection at $name.$e1',
      'Casual' => 'New drops just landed at $name!$e1',
      'Hype' => 'IT IS HERE! Big energy at $name today!$e1',
      'Funny' =>
        'Your wallet might forgive us, your friends won’t — new at $name.$e1',
      'Luxury' => 'Crafted for timeless elegance. Discover $name.$e1',
      'Inspirational' =>
        'Every great journey starts with one bold step at $name.$e1',
      _ => 'Hey friends! Something fresh just arrived at $name.$e1',
    };

    if (length == 'Short') {
      return '$opener Visit us today.$e2'.trim();
    }
    if (length == 'Long') {
      return '$opener\n\nWe put extra care into every detail so you get the best quality and experience every single time. Whether you are stopping by for the first time or coming back for your favorites, we cannot wait to welcome you.\n\nTap the link or message us now!$e2';
    }
    return '$opener\nMade with care for your everyday moments. Stop by or message us to grab yours today.$e2';
  }

  static Future<void> saveDraftProgress(
    Map<String, dynamic> data,
    int step,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_draftKey, jsonEncode(data));
    await prefs.setInt(_stepKey, step);
  }

  static Future<(Map<String, dynamic>?, int)> loadDraftProgress() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_draftKey);
    final step = prefs.getInt(_stepKey) ?? 0;
    if (raw == null) return (null, 0);
    try {
      return (Map<String, dynamic>.from(jsonDecode(raw)), step);
    } catch (_) {
      return (null, 0);
    }
  }

  static Future<void> clearDraftProgress() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_draftKey);
    await prefs.remove(_stepKey);
  }

  static Future<bool> isReminderDismissed() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_reminderDismissedKey) ?? false;
  }

  static Future<void> setReminderDismissed(bool dismissed) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_reminderDismissedKey, dismissed);
  }
}

/// Live preview card showing how logo, brand color, and name look on a post.
class BrandPreviewCard extends StatelessWidget {
  final String businessName;
  final String category;
  final Color brandColor;
  final Uint8List? logoBytes;

  const BrandPreviewCard({
    super.key,
    required this.businessName,
    required this.category,
    required this.brandColor,
    this.logoBytes,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.pkColors;
    final displayName = businessName.trim().isEmpty
        ? 'Your Page Name'
        : businessName.trim();

    return AnimatedContainer(
      duration: MediaQuery.of(context).disableAnimations
          ? Duration.zero
          : const Duration(milliseconds: 220),
      padding: const EdgeInsets.all(PkSpacing.md),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(PkRadius.card),
        border: Border.all(
          color: brandColor.withValues(alpha: 0.55),
          width: 1.5,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: c.surfaceRaised,
              borderRadius: BorderRadius.circular(PkRadius.card),
              border: Border.all(color: c.borderSubtle),
            ),
            clipBehavior: Clip.antiAlias,
            child: logoBytes != null
                ? Padding(
                    padding: const EdgeInsets.all(6),
                    child: Image.memory(logoBytes!, fit: BoxFit.contain),
                  )
                : Center(
                    child: Text(
                      displayName.characters.first.toUpperCase(),
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: brandColor,
                      ),
                    ),
                  ),
          ),
          const SizedBox(width: PkSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.pkText.titleMedium,
                ),
                const SizedBox(height: PkSpacing.xxs),
                Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: brandColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: PkSpacing.xs),
                    Flexible(
                      child: Text(
                        category.isEmpty ? 'Brand preview' : category,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.pkText.bodySmall?.copyWith(
                          color: c.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
