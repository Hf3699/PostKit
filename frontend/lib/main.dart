import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'app/router.dart';
import 'app/theme.dart';
import 'services/api_client.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

  await Supabase.initialize(
    url: const String.fromEnvironment(
      'SUPABASE_URL',
      defaultValue: 'https://monymgtpdwxjlensbgtq.supabase.co',
    ),
    publishableKey: const String.fromEnvironment(
      'SUPABASE_KEY',
      defaultValue: 'sb_publishable_-AekOeHzZ2m9e-uWzriO1Q_6vnMHHXo',
    ),
  );

  runApp(const ProviderScope(child: PostKitApp()));
  unawaited(ApiClient().ping().catchError((_) {}));
}

class PostKitApp extends ConsumerWidget {
  const PostKitApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);

    return MaterialApp.router(
      title: 'PostKit',
      theme: buildPostKitDarkTheme(),
      darkTheme: buildPostKitDarkTheme(),
      themeMode: ThemeMode.dark,
      routerConfig: router,
      debugShowCheckedModeBanner: false,
    );
  }
}
