import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:ui_web' as ui_web;
import 'package:flutter/foundation.dart';
import 'package:quantum_forge/core/performance/adaptive_quality_governor.dart';
import 'package:web/web.dart' as web;

/// WebGL Three.js Multi-Organ Physics Twin Bridge via `dart:js_interop`.
class OrganMapThreeBridge {
  static const String viewType = 'quantum-forge-organ-map-3d';
  static bool _factoryRegistered = false;
  static final Map<int, OrganMapThreeBridge> _bridges = {};

  final int _viewId;
  final web.HTMLDivElement _element;
  JSObject? _instance;
  bool _disposed = false;
  bool _initScheduled = false;

  ValueChanged<int>? onOrganSelected;

  OrganMapThreeBridge._(this._viewId, this._element);

  static bool get isSupported {
    try {
      final global = web.window as JSObject;
      return global.has('initOrganMapThreeViewer') &&
          global.getProperty('initOrganMapThreeViewer'.toJS) != null;
    } catch (_) {
      return false;
    }
  }

  static void ensureViewFactory() {
    if (_factoryRegistered) return;
    _factoryRegistered = true;

    ui_web.platformViewRegistry.registerViewFactory(viewType, (int viewId) {
      final el = web.HTMLDivElement()
        ..id = 'qf-organ-map-3d-$viewId'
        ..style.width = '100%'
        ..style.height = '100%'
        ..style.minHeight = '360px'
        ..style.display = 'block'
        ..style.position = 'relative'
        ..style.overflow = 'hidden'
        ..style.backgroundColor = '#0B1324';

      final bridge = OrganMapThreeBridge._(viewId, el);
      _bridges[viewId] = bridge;
      bridge._scheduleInit();
      return el;
    });
  }

  static OrganMapThreeBridge? forView(int viewId) => _bridges[viewId];

  void _scheduleInit() {
    if (_initScheduled || _disposed) return;
    _initScheduled = true;
    web.window.requestAnimationFrame(((num _) {
      if (_disposed) return;
      _initInstance();
    }).toJS);
  }

  void _initInstance() {
    try {
      final global = web.window as JSObject;
      final opts = JSObject()
        ..setProperty('renderMode'.toJS, 'photorealistic'.toJS)
        ..setProperty('showTags'.toJS, true.toJS);
      _instance = global.callMethod(
        'initOrganMapThreeViewer'.toJS,
        _element.id.toJS,
        opts,
      ) as JSObject?;

      if (_instance != null) {
        _instance!.setProperty(
          'onOrganSelected'.toJS,
          ((JSNumber idx) {
            onOrganSelected?.call(idx.toDartInt);
          }).toJS,
        );
        final budget = AdaptiveQualityGovernor.instance.budgetNotifier.value;
        final renderer = _instance!.getProperty('renderer'.toJS) as JSObject?;
        renderer?.callMethod(
          'setPixelRatio'.toJS,
          (web.window.devicePixelRatio.clamp(1.0, budget.maxWebGlPixelRatio)).toJS,
        );
      }
    } catch (_) {}
  }

  void setRenderMode(String mode) {
    if (_disposed || _instance == null) return;
    try {
      _instance!.callMethod('applyRenderMode'.toJS, mode.toJS);
    } catch (_) {}
  }

  void setCutawayDepth(double depth) {
    if (_disposed || _instance == null) return;
    try {
      _instance!.callMethod('setCutawayDepth'.toJS, depth.toJS);
    } catch (_) {}
  }

  void setShowTags(bool show) {
    if (_disposed || _instance == null) return;
    try {
      _instance!.callMethod('setShowTags'.toJS, show.toJS);
    } catch (_) {}
  }

  void focusOrgan(int organIndex) {
    if (_disposed || _instance == null) return;
    try {
      _instance!.callMethod('focusOrgan'.toJS, organIndex.toJS);
    } catch (_) {}
  }

  void zoomBy(double factor) {
    if (_disposed || _instance == null) return;
    try {
      _instance!.callMethod('zoomBy'.toJS, factor.toJS);
    } catch (_) {}
  }

  void resetCamera() {
    if (_disposed || _instance == null) return;
    try {
      _instance!.callMethod('resetCamera'.toJS);
    } catch (_) {}
  }

  void setCameraPreset(String preset) {
    if (_disposed || _instance == null) return;
    try {
      _instance!.callMethod('setCameraPreset'.toJS, preset.toJS);
    } catch (_) {}
  }

  void setTimeScale(double speed) {
    if (_disposed || _instance == null) return;
    try {
      _instance!.callMethod('setTimeScale'.toJS, speed.toJS);
    } catch (_) {}
  }

  void setPaused(bool paused) {
    if (_disposed || _instance == null) return;
    try {
      _instance!.callMethod('setPaused'.toJS, paused.toJS);
    } catch (_) {}
  }

  void setCyclePhase(double phase) {
    if (_disposed || _instance == null) return;
    try {
      _instance!.callMethod('setCyclePhase'.toJS, phase.toJS);
    } catch (_) {}
  }

  void updateTwinState(Map<String, dynamic> state) {
    if (_disposed || _instance == null) return;
    try {
      final jsObj = state.jsify();
      if (jsObj != null) {
        _instance!.callMethod('updateTwinState'.toJS, jsObj);
      }
    } catch (_) {}
  }

  void handleResize() {
    if (_disposed || _instance == null) return;
    try {
      _instance!.callMethod('handleResize'.toJS);
    } catch (_) {}
  }

  void dispose() {
    _disposed = true;
    _bridges.remove(_viewId);
    try {
      _instance?.callMethod('dispose'.toJS);
    } catch (_) {}
    _instance = null;
  }
}
