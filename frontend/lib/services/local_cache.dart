import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// SharedPreferences cache names are scoped to the signed-in Supabase user.
class LocalCache {
  static String _key(String userId, String name) => 'postkit:$userId:$name';

  static Future<Map<String, dynamic>?> readMap(
    String userId,
    String name,
  ) async {
    final value = (await SharedPreferences.getInstance()).getString(
      _key(userId, name),
    );
    if (value == null) return null;
    try {
      return Map<String, dynamic>.from(jsonDecode(value) as Map);
    } catch (_) {
      return null;
    }
  }

  static Future<List<Map<String, dynamic>>?> readList(
    String userId,
    String name,
  ) async {
    final value = (await SharedPreferences.getInstance()).getString(
      _key(userId, name),
    );
    if (value == null) return null;
    try {
      return (jsonDecode(value) as List)
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();
    } catch (_) {
      return null;
    }
  }

  static Future<void> write(String userId, String name, Object value) async {
    await (await SharedPreferences.getInstance()).setString(
      _key(userId, name),
      jsonEncode(value),
    );
  }

  static Future<String?> readString(String userId, String name) async =>
      (await SharedPreferences.getInstance()).getString(_key(userId, name));

  static Future<void> writeString(
    String userId,
    String name,
    String value,
  ) async {
    await (await SharedPreferences.getInstance()).setString(
      _key(userId, name),
      value,
    );
  }

  static Future<bool?> readOnboarding(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getBool(_key(userId, 'onboarding_allowed'));
    return value;
  }

  static Future<void> writeOnboarding(String userId, bool allowed) async {
    await (await SharedPreferences.getInstance()).setBool(
      _key(userId, 'onboarding_allowed'),
      allowed,
    );
  }

  static Future<void> clearUser(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    for (final key in prefs.getKeys().where(
      (key) => key.startsWith('postkit:$userId:'),
    )) {
      await prefs.remove(key);
    }
  }
}
