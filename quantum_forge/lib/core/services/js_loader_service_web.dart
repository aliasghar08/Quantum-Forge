import 'dart:js_interop';

@JS('qfLoadCardiacScripts')
external JSPromise<JSAny?>? _qfLoadCardiacScripts();

@JS('qfLoadNeuroScripts')
external JSPromise<JSAny?>? _qfLoadNeuroScripts();

@JS('qfLoadNephroScripts')
external JSPromise<JSAny?>? _qfLoadNephroScripts();

@JS('qfLoadPulmoScripts')
external JSPromise<JSAny?>? _qfLoadPulmoScripts();

@JS('qfLoadDentalScripts')
external JSPromise<JSAny?>? _qfLoadDentalScripts();

Future<void> loadCardiacScripts() async {
  try {
    final p = _qfLoadCardiacScripts();
    if (p != null) await p.toDart;
  } catch (_) {}
}

Future<void> loadNeuroScripts() async {
  try {
    final p = _qfLoadNeuroScripts();
    if (p != null) await p.toDart;
  } catch (_) {}
}

Future<void> loadNephroScripts() async {
  try {
    final p = _qfLoadNephroScripts();
    if (p != null) await p.toDart;
  } catch (_) {}
}

Future<void> loadPulmoScripts() async {
  try {
    final p = _qfLoadPulmoScripts();
    if (p != null) await p.toDart;
  } catch (_) {}
}

Future<void> loadDentalScripts() async {
  try {
    final p = _qfLoadDentalScripts();
    if (p != null) await p.toDart;
  } catch (_) {}
}
