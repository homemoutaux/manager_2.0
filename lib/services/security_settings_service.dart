import 'package:shared_preferences/shared_preferences.dart';

class SecuritySettingsService {
  static Future<void> setAuthMethod(String key, String method) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('auth_method_$key', method);
  }

  static Future<String> getAuthMethod(String key) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('auth_method_$key') ?? '';
  }

  static Future<bool> requiresAuthentication(String key) async {
    final method = await getAuthMethod(key);
    return method == 'biometric' || method == 'pin';
  }

  static Future<bool> isSecure(String key) async {
    final method = await getAuthMethod(key);
    return method == 'biometric' || method == 'pin';
  }

  static Future<bool> isSettingsProtected() async {
    return requiresAuthentication('settings');
  }

  static Future<void> setSettingsProtected(String method) async {
    await setAuthMethod('settings', method);
  }
}