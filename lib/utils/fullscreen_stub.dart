// lib/utils/fullscreen_stub.dart
/// Fallback pour plateformes non-web (WebFullscreen utilisé en import conditionnel).
class WebFullscreen {
  static bool get isSupported => false;
  static Future<void> enter() async {}
  static Future<void> exit() async {}
  static Future<bool> isFullscreen() async => false;
}
