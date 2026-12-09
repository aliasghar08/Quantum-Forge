import 'dart:async';
import 'dart:js_interop';
import 'package:web/web.dart' as web;

/// Dynamically injects external JS modules on demand on Flutter Web so heavy
/// specialty engines (like NeuroLab's Three.js engine) never bloat cold-start.
class JsLoaderService {
  JsLoaderService._();

  static final Map<String, Future<void>> _inFlight = {};
  static final Set<String> _loaded = {};

  static Future<void> ensureScriptLoaded(String src) {
    if (_loaded.contains(src)) return Future.value();
    final existing = _inFlight[src];
    if (existing != null) return existing;

    // Check if script tag is already present in DOM
    final scripts = web.document.querySelectorAll('script[src*="${src.split('?').first}"]');
    if (scripts.length > 0) {
      _loaded.add(src);
      return Future.value();
    }

    final completer = Completer<void>();
    _inFlight[src] = completer.future;

    final script = web.document.createElement('script') as web.HTMLScriptElement;
    script.src = src;
    script.async = true;
    script.onload = ((web.Event _) {
      _loaded.add(src);
      _inFlight.remove(src);
      if (!completer.isCompleted) completer.complete();
    }).toJS;
    script.onerror = ((web.Event _) {
      _inFlight.remove(src);
      if (!completer.isCompleted) completer.complete();
    }).toJS;

    web.document.head?.appendChild(script);
    return completer.future;
  }
}
