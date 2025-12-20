// lib/utils/fullscreen_web.dart
import 'dart:html' as html;

class WebFullscreen {
  /// On considère supporté si le documentElement existe.
  static bool get isSupported => html.document.documentElement != null;

  /// Demande le plein écran (gère les variantes `void`/`Future`).
  static Future<void> enter() async {
    final el = html.document.documentElement;
    if (el == null) return;
    try {
      final dynamic fn = (el as dynamic).requestFullscreen;
      if (fn is Function) {
        final dynamic res = fn.call();
        if (res is Future) {
          await res;
        }
      }
    } catch (_) {
      // ignore
    }
  }

  /// Quitte le plein écran (gère les variantes `void`/`Future`).
  static Future<void> exit() async {
    try {
      final dynamic fn = (html.document as dynamic).exitFullscreen;
      if (fn is Function) {
        final dynamic res = fn.call();
        if (res is Future) {
          await res;
        }
      }
    } catch (_) {
      // ignore
    }
  }

  /// Indique si on est actuellement en plein écran.
  static Future<bool> isFullscreen() async {
    try {
      return html.document.fullscreenElement != null;
    } catch (_) {
      return false;
    }
  }
}
