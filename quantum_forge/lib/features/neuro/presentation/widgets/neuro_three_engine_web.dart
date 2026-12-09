// ============================================================================
// NeuroLab Three.js Engine — Web Implementation
// ----------------------------------------------------------------------------
// Bridges Flutter Web platform views to Three.js NeuroLabThree in JS.
// 100% type-safe via dart:js_interop, dart:ui_web, and package:web.
// ============================================================================

import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:ui_web' as ui_web;
import 'package:web/web.dart' as web;

class NeuroLabThreeBridge {
  static const String brainViewType = 'neurolab-brain-3d';
  static const String dsaViewType = 'neurolab-dsa-xray';

  static bool _factoriesRegistered = false;
  static final Map<int, NeuroLabThreeBridge> _brainBridges = {};
  static final Map<int, NeuroLabThreeBridge> _dsaBridges = {};
  static NeuroLabThreeBridge? _latestBrainBridge;
  static NeuroLabThreeBridge? _latestDsaBridge;

  static NeuroLabThreeBridge? get latestBrainBridge => _latestBrainBridge;
  static NeuroLabThreeBridge? get latestDsaBridge => _latestDsaBridge;

  final int _viewId;
  final web.HTMLDivElement _element;
  final bool _isDsa;
  JSObject? _viewer;
  bool _initScheduled = false;
  bool _disposed = false;
  bool hasFailed = false;

  bool get hasActiveViewer => _viewer != null;

  NeuroLabThreeBridge._(this._viewId, this._element, this._isDsa);

  static bool get isSupported {
    try {
      final global = web.window as JSObject;
      return global.has('NeuroLabThree') && global.getProperty('NeuroLabThree'.toJS) != null;
    } catch (_) {
      return false;
    }
  }

  static void ensureViewFactories() {
    if (_factoriesRegistered) return;
    _factoriesRegistered = true;

    // Brain 3D Platform View
    ui_web.platformViewRegistry.registerViewFactory(brainViewType, (int viewId) {
      final element = web.HTMLDivElement()
        ..id = 'neurolab-brain-container-$viewId'
        ..style.width = '100%'
        ..style.height = '100%'
        ..style.position = 'relative'
        ..style.overflow = 'hidden'
        ..style.backgroundColor = '#060911';

      final bridge = NeuroLabThreeBridge._(viewId, element, false);
      _brainBridges[viewId] = bridge;
      _latestBrainBridge = bridge;
      bridge._scheduleInit();
      return element;
    });

    // Biplane DSA Platform View
    ui_web.platformViewRegistry.registerViewFactory(dsaViewType, (int viewId) {
      final element = web.HTMLDivElement()
        ..id = 'neurolab-dsa-container-$viewId'
        ..style.width = '100%'
        ..style.height = '100%'
        ..style.position = 'relative'
        ..style.overflow = 'hidden'
        ..style.backgroundColor = '#d1d5db';

      final bridge = NeuroLabThreeBridge._(viewId, element, true);
      _dsaBridges[viewId] = bridge;
      _latestDsaBridge = bridge;
      bridge._scheduleInit();
      return element;
    });
  }

  static NeuroLabThreeBridge? forBrainView(int viewId) {
    final bridge = _brainBridges[viewId];
    bridge?._scheduleInit();
    return bridge;
  }

  static NeuroLabThreeBridge? forDsaView(int viewId) {
    final bridge = _dsaBridges[viewId];
    bridge?._scheduleInit();
    return bridge;
  }

  void _scheduleInit() {
    if (_initScheduled || _viewer != null || _disposed) return;
    _initScheduled = true;

    web.window.requestAnimationFrame(((num _) {
      _initScheduled = false;
      if (_disposed || _viewer != null) return;
      _attachViewer();
    }).toJS);
  }

  void _attachViewer() {
    if (!isSupported) {
      hasFailed = true;
      return;
    }

    try {
      final global = web.window as JSObject;
      final hub = global.getProperty('NeuroLabThree'.toJS) as JSObject?;
      if (hub == null) {
        hasFailed = true;
        return;
      }

      if (_isDsa) {
        final options = JSObject();
        options.setProperty('id'.toJS, 'dsa_view_$_viewId'.toJS);
        options.setProperty('projection'.toJS, 'ap'.toJS);
        _viewer = hub.callMethod('initDsaViewer'.toJS, _element, options) as JSObject?;
      } else {
        final options = JSObject();
        options.setProperty('id'.toJS, 'brain_view_$_viewId'.toJS);
        options.setProperty('initialLayer'.toJS, 'all'.toJS);
        _viewer = hub.callMethod('initBrainViewer'.toJS, _element, options) as JSObject?;
      }
    } catch (_) {
      hasFailed = true;
    }
  }

  void setLayer(String layer) {
    if (_viewer == null) return;
    try {
      _viewer!.callMethod('setLayer'.toJS, layer.toJS);
    } catch (_) {}
  }

  void setSpinalLevel(String level) {
    if (_viewer == null) return;
    try {
      _viewer!.callMethod('setSpinalLevel'.toJS, level.toJS);
    } catch (_) {}
  }

  void setAneurysmActive(bool active) {
    if (_viewer == null) return;
    try {
      _viewer!.callMethod('setAneurysmActive'.toJS, active.toJS);
    } catch (_) {}
  }

  void setM1OcclusionActive(bool active) {
    if (_viewer == null) return;
    try {
      _viewer!.callMethod('setM1OcclusionActive'.toJS, active.toJS);
    } catch (_) {}
  }

  void deployThrombectomy() {
    if (_viewer == null) return;
    try {
      _viewer!.callMethod('deployThrombectomy'.toJS);
    } catch (_) {}
  }

  void deployAneurysmCoils() {
    if (_viewer == null) return;
    try {
      _viewer!.callMethod('deployAneurysmCoils'.toJS);
    } catch (_) {}
  }

  void setDsaProjection(String projection) {
    if (_viewer == null) return;
    try {
      _viewer!.callMethod('setProjection'.toJS, projection.toJS);
    } catch (_) {}
  }

  void injectContrast() {
    if (_viewer == null) return;
    try {
      _viewer!.callMethod('injectContrast'.toJS);
    } catch (_) {}
  }

  void resetCamera() {
    if (_viewer == null) return;
    try {
      _viewer!.callMethod('resetCamera'.toJS);
    } catch (_) {}
  }

  void pauseRenderLoop() {
    if (_viewer == null) return;
    try {
      _viewer!.callMethod('pauseRenderLoop'.toJS);
    } catch (_) {}
  }

  void resumeRenderLoop() {
    if (_viewer == null) return;
    try {
      _viewer!.callMethod('resumeRenderLoop'.toJS);
    } catch (_) {}
  }

  void setQualityBudget({
    required String tierName,
    required double maxWebGlPixelRatio,
    required int sphereSegments,
  }) {
    if (_viewer == null) return;
    try {
      final budget = JSObject();
      budget.setProperty('tierName'.toJS, tierName.toJS);
      budget.setProperty('maxWebGlPixelRatio'.toJS, maxWebGlPixelRatio.toJS);
      budget.setProperty('sphereSegments'.toJS, sphereSegments.toJS);
      _viewer!.callMethod('setQualityBudget'.toJS, budget);
    } catch (_) {}
  }

  void setLowFpsFallback(void Function()? callback) {
    if (_viewer == null) return;
    try {
      if (callback == null) {
        _viewer!.callMethod('setLowFpsFallback'.toJS, null);
      } else {
        _viewer!.callMethod('setLowFpsFallback'.toJS, (() => callback()).toJS);
      }
    } catch (_) {}
  }

  void setCutawayDepth(double depth) {
    if (_viewer == null) return;
    try {
      _viewer!.callMethod('setCutawayDepth'.toJS, depth.toJS);
    } catch (_) {}
  }

  Map<String, double>? getCameraState() {
    if (_viewer == null) return null;
    try {
      final res = _viewer!.callMethod('getCameraState'.toJS) as JSObject?;
      if (res == null) return null;
      return {
        'px': (res.getProperty('px'.toJS) as JSNumber?)?.toDartDouble ?? 0.0,
        'py': (res.getProperty('py'.toJS) as JSNumber?)?.toDartDouble ?? 15.0,
        'pz': (res.getProperty('pz'.toJS) as JSNumber?)?.toDartDouble ?? 55.0,
        'tx': (res.getProperty('tx'.toJS) as JSNumber?)?.toDartDouble ?? 0.0,
        'ty': (res.getProperty('ty'.toJS) as JSNumber?)?.toDartDouble ?? 2.0,
        'tz': (res.getProperty('tz'.toJS) as JSNumber?)?.toDartDouble ?? 0.0,
      };
    } catch (_) {
      return null;
    }
  }

  void setCameraState(Map<String, double>? state) {
    if (_viewer == null || state == null) return;
    try {
      final obj = JSObject();
      state.forEach((k, v) => obj.setProperty(k.toJS, v.toJS));
      _viewer!.callMethod('setCameraState'.toJS, obj);
    } catch (_) {}
  }

  List<Map<String, dynamic>> projectLandmarks(List<Map<String, dynamic>> landmarks) {
    if (_viewer == null) return const [];
    try {
      final jsArr = landmarks.map((lm) {
        final obj = JSObject();
        obj.setProperty('id'.toJS, (lm['id']?.toString() ?? '').toJS);
        obj.setProperty('label'.toJS, (lm['label']?.toString() ?? '').toJS);
        obj.setProperty('x'.toJS, ((lm['x'] as num?)?.toDouble() ?? 0.0).toJS);
        obj.setProperty('y'.toJS, ((lm['y'] as num?)?.toDouble() ?? 0.0).toJS);
        obj.setProperty('z'.toJS, ((lm['z'] as num?)?.toDouble() ?? 0.0).toJS);
        return obj;
      }).toList().toJS;
      final res = _viewer!.callMethod('projectLandmarks'.toJS, jsArr) as JSArray?;
      if (res == null) return const [];
      final out = <Map<String, dynamic>>[];
      for (final item in res.toDart) {
        final o = item as JSObject;
        out.add({
          'id': (o.getProperty('id'.toJS) as JSString?)?.toDart ?? '',
          'anchorX': (o.getProperty('anchorX'.toJS) as JSNumber?)?.toDartDouble ?? 0.0,
          'anchorY': (o.getProperty('anchorY'.toJS) as JSNumber?)?.toDartDouble ?? 0.0,
          'labelX': (o.getProperty('labelX'.toJS) as JSNumber?)?.toDartDouble ?? 0.0,
          'labelY': (o.getProperty('labelY'.toJS) as JSNumber?)?.toDartDouble ?? 0.0,
          'opacity': (o.getProperty('opacity'.toJS) as JSNumber?)?.toDartDouble ?? 1.0,
          'interactive': (o.getProperty('interactive'.toJS) as JSBoolean?)?.toDart ?? true,
        });
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  void handleResize() {
    if (_viewer == null) return;
    try {
      _viewer!.callMethod('_onResize'.toJS);
    } catch (_) {}
  }

  void dispose() {
    _disposed = true;
    if (_isDsa) {
      _dsaBridges.remove(_viewId);
      if (_latestDsaBridge == this) _latestDsaBridge = null;
    } else {
      _brainBridges.remove(_viewId);
      if (_latestBrainBridge == this) _latestBrainBridge = null;
    }

    if (_viewer != null) {
      try {
        _viewer!.callMethod('dispose'.toJS);
      } catch (_) {}
      _viewer = null;
    }
  }
}

