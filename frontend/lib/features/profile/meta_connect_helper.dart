import 'dart:async';
import '../../shared/widgets/pk_modal.dart';
import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../app/theme.dart';
import '../../services/api_client.dart';

/// Launches Meta OAuth (Facebook + Instagram), waits for the deep-link callback,
/// fetches all Pages & linked Instagram accounts, and lets the user choose.
Future<bool> connectMetaAccount(BuildContext context, ApiClient api) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  void showMessage(String message) {
    if (!navigator.mounted) return;
    ScaffoldMessenger.of(
      navigator.context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  try {
    final auth = await api.getMetaAuthUrl();
    final url = Uri.parse(auth['url'] as String);

    final completer = Completer<Uri>();
    final sub = AppLinks().uriLinkStream.listen((uri) {
      if (uri.scheme == 'com.socialmarketing.app' &&
          uri.host == 'social-callback' &&
          !completer.isCompleted) {
        completer.complete(uri);
      }
    });

    final launched = await launchUrl(url, mode: LaunchMode.externalApplication);
    if (!launched) {
      await sub.cancel();
      showMessage('Could not open browser for Facebook login.');
      return false;
    }

    Uri callbackUri;
    try {
      callbackUri = await completer.future.timeout(const Duration(minutes: 3));
    } finally {
      await sub.cancel();
    }

    final error = callbackUri.queryParameters['error'];
    final code = callbackUri.queryParameters['code'];
    final state = callbackUri.queryParameters['state'] ?? '';

    if (error != null && error.isNotEmpty) {
      showMessage('Meta authorization cancelled: $error');
      return false;
    }
    if (code == null || code.isEmpty) {
      showMessage('Facebook did not return a login code. Please try again.');
      return false;
    }

    final pages = await api.fetchMetaPages(code: code, state: state);
    if (!navigator.mounted) return false;
    if (pages.isEmpty) {
      showMessage('No Facebook Pages or Instagram Business accounts found.');
      return false;
    }

    final selected = await _showMetaAccountPicker(navigator.context, pages);
    if (selected == null) {
      showMessage('Account selection was cancelled.');
      return false;
    }
    if (selected.isEmpty) {
      showMessage('Select at least one account to add.');
      return false;
    }

    await api.saveSelectedMetaAccounts(selected);
    showMessage('Added ${selected.length} account(s).');
    return true;
  } catch (e) {
    showMessage('Meta connect failed: $e');
    return false;
  }
}

Future<List<Map<String, dynamic>>?> _showMetaAccountPicker(
  BuildContext context,
  List<Map<String, dynamic>> pages,
) {
  final selected = Set<int>.from(List.generate(pages.length, (i) => i));
  return showPkModalBottomSheet<List<Map<String, dynamic>>>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    backgroundColor: context.pkColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(PkRadius.sheet)),
    ),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheetState) => Padding(
        padding: EdgeInsets.fromLTRB(
          PkSpacing.lg,
          PkSpacing.lg,
          PkSpacing.lg,
          MediaQuery.paddingOf(ctx).bottom + PkSpacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Choose accounts to add', style: ctx.pkText.headlineSmall),
            const SizedBox(height: PkSpacing.xs),
            Text(
              'Select the Facebook Pages and Instagram accounts to connect.',
              style: ctx.pkText.bodySmall?.copyWith(
                color: ctx.pkColors.textSecondary,
              ),
            ),
            const SizedBox(height: PkSpacing.md),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 320),
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: pages.length,
                itemBuilder: (_, i) {
                  final page = pages[i];
                  final isInstagram = page['platform'] == 'instagram';
                  return CheckboxListTile(
                    value: selected.contains(i),
                    onChanged: (checked) => setSheetState(() {
                      if (checked == true) {
                        selected.add(i);
                      } else {
                        selected.remove(i);
                      }
                    }),
                    secondary: Icon(
                      isInstagram
                          ? Icons.camera_alt_rounded
                          : Icons.facebook_rounded,
                      color: isInstagram
                          ? const Color(0xFFE1306C)
                          : const Color(0xFF1877F2),
                    ),
                    title: Text((page['account_name'] ?? 'Account').toString()),
                    subtitle: Text(
                      isInstagram ? 'Instagram Business' : 'Facebook Page',
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: PkSpacing.md),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: selected.isEmpty
                    ? null
                    : () => Navigator.pop(
                        ctx,
                        selected.map((i) => pages[i]).toList(),
                      ),
                child: Text('Add selected (${selected.length})'),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
