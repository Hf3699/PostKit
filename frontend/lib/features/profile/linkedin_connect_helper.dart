import 'dart:async';
import 'package:app_links/app_links.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../services/api_client.dart';

/// Launches LinkedIn OAuth, waits for the deep-link callback from the backend,
/// then saves the connected LinkedIn profile. Returns true when connected.
Future<bool> connectLinkedInAccount(BuildContext context, ApiClient api) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  void showMessage(String message) {
    if (!navigator.mounted) return;
    ScaffoldMessenger.of(
      navigator.context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  StreamSubscription<Uri>? sub;
  try {
    final auth = await api.getLinkedInAuthUrl();
    final url = Uri.parse(auth['url'] as String);

    final completer = Completer<Uri>();
    sub = AppLinks().uriLinkStream.listen((uri) {
      if (uri.scheme == 'com.socialmarketing.app' &&
          uri.host == 'social-callback' &&
          uri.queryParameters['provider'] == 'linkedin' &&
          !completer.isCompleted) {
        completer.complete(uri);
      }
    });

    final launched = await launchUrl(url, mode: LaunchMode.externalApplication);
    if (!launched) {
      showMessage('Could not open browser for LinkedIn login.');
      return false;
    }

    final callbackUri = await completer.future.timeout(
      const Duration(minutes: 3),
    );

    final error = callbackUri.queryParameters['error'];
    final code = callbackUri.queryParameters['code'];
    final state = callbackUri.queryParameters['state'] ?? '';

    if (error != null && error.isNotEmpty) {
      showMessage('LinkedIn authorization cancelled: $error');
      return false;
    }
    if (code == null || code.isEmpty) {
      showMessage('LinkedIn did not return a login code. Please try again.');
      return false;
    }

    final result = await api.connectLinkedIn(code: code, state: state);
    showMessage('Connected LinkedIn: ${result['name'] ?? 'account'}');
    return true;
  } on TimeoutException {
    showMessage('LinkedIn login timed out. Please try again.');
    return false;
  } on DioException catch (e) {
    final data = e.response?.data;
    final detail = data is Map ? data['detail'] : null;
    showMessage('LinkedIn connect failed: ${detail ?? e.message ?? e}');
    return false;
  } catch (e) {
    showMessage('LinkedIn connect failed: $e');
    return false;
  } finally {
    await sub?.cancel();
  }
}
