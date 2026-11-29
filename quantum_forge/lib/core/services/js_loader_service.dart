import 'js_loader_service_stub.dart'
    if (dart.library.js_interop) 'js_loader_service_web.dart' as impl;

abstract class JsLoaderService {
  static Future<void> loadCardiacScripts() => impl.loadCardiacScripts();
  static Future<void> loadNeuroScripts() => impl.loadNeuroScripts();
  static Future<void> loadNephroScripts() => impl.loadNephroScripts();
  static Future<void> loadPulmoScripts() => impl.loadPulmoScripts();
  static Future<void> loadDentalScripts() => impl.loadDentalScripts();
}
