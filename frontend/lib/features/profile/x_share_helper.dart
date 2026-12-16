import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:gal/gal.dart';
import 'package:url_launcher/url_launcher.dart';

/// Plain-language explanation of how X works in PostKit. Shown wherever a user
/// could expect X to behave like the other platforms.
const xFallbackPoints = <String>[
  'X charges for automatic posting, so PostKit cannot post to X for you.',
  'Instead, PostKit opens X with your caption ready. You tap Post yourself.',
  'X cannot receive the image automatically. Save it to your gallery first, then attach it.',
  'PostKit cannot see likes, comments or reach for posts made on X.',
];

Future<void> showXInfoDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('How X works in PostKit'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final point in xFallbackPoints)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('•  '),
                  Expanded(child: Text(point)),
                ],
              ),
            ),
          const SizedBox(height: 4),
          const Text(
            'There is nothing to connect. Open a draft and use the X card.',
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Got it'),
        ),
      ],
    ),
  );
}

void _toast(BuildContext context, String message) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));
}

/// Opens X's compose screen with [caption] prefilled. The caption is also
/// copied to the clipboard in case the X app drops the prefilled text.
Future<void> openXCompose(BuildContext context, String caption) async {
  final text = caption.trim();
  if (text.isEmpty) {
    _toast(context, 'Write a caption first.');
    return;
  }
  try {
    await Clipboard.setData(ClipboardData(text: text));
    final uri = Uri.https('x.com', '/intent/post', {'text': text});
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok) _toast(context, 'Could not open X. Your caption is copied.');
  } catch (e) {
    _toast(context, 'Could not open X: $e');
  }
}

/// Saves the post image to the gallery so the user can attach it in X.
Future<void> saveImageForX(BuildContext context, Uint8List bytes) async {
  try {
    await Gal.putImageBytes(
      bytes,
      name: 'postkit_x_${DateTime.now().millisecondsSinceEpoch}',
    );
    _toast(context, 'Image saved to your gallery. Attach it in X.');
  } catch (e) {
    _toast(context, 'Could not save image: $e');
  }
}
