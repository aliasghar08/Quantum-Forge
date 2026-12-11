import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'package:web/web.dart' as web;

/// Real browser multithreading via dedicated Web Workers (`workers/trajectory_worker.js`
/// and `workers/search_worker.js`) so trajectory math and hot-index gzip/JSON
/// parsing never block Flutter CanvasKit or WebGL on the main thread.
class WebWorkerBridge {
  WebWorkerBridge._();

  static web.Worker? _trajWorker;
  static web.Worker? _searchWorker;
  static int _nextId = 1;
  static final Map<int, Completer<JSObject>> _pendingTraj = {};
  static final Map<int, Completer<JSObject>> _pendingSearch = {};

  static bool get isSupported {
    try {
      return (web.window as JSObject).has('Worker');
    } catch (_) {
      return false;
    }
  }

  static web.Worker? _ensureTrajWorker() {
    if (!isSupported) return null;
    if (_trajWorker != null) return _trajWorker;
    try {
      final w = web.Worker('workers/trajectory_worker.js'.toJS);
      w.onmessage = ((web.MessageEvent ev) {
        final data = ev.data;
        if (data == null) return;
        final obj = data as JSObject;
        final id = (obj.getProperty('id'.toJS) as JSNumber?)?.toDartInt;
        if (id != null && _pendingTraj.containsKey(id)) {
          _pendingTraj.remove(id)!.complete(obj);
        }
      }).toJS;
      _trajWorker = w;
      return w;
    } catch (_) {
      return null;
    }
  }

  static web.Worker? _ensureSearchWorker() {
    if (!isSupported) return null;
    if (_searchWorker != null) return _searchWorker;
    try {
      final w = web.Worker('workers/search_worker.js'.toJS);
      w.onmessage = ((web.MessageEvent ev) {
        final data = ev.data;
        if (data == null) return;
        final obj = data as JSObject;
        final id = (obj.getProperty('id'.toJS) as JSNumber?)?.toDartInt;
        if (id != null && _pendingSearch.containsKey(id)) {
          _pendingSearch.remove(id)!.complete(obj);
        }
      }).toJS;
      _searchWorker = w;
      return w;
    } catch (_) {
      return null;
    }
  }

  static Future<Map<String, dynamic>?> computeTrajectory({
    required String reactantXyz,
    required String productXyz,
    required String templateName,
    required double referenceEa,
    required int frameCount,
  }) async {
    final w = _ensureTrajWorker();
    if (w == null) return null;
    final id = _nextId++;
    final completer = Completer<JSObject>();
    _pendingTraj[id] = completer;

    final payload = JSObject()
      ..setProperty('id'.toJS, id.toJS)
      ..setProperty('reactantXyz'.toJS, reactantXyz.toJS)
      ..setProperty('productXyz'.toJS, productXyz.toJS)
      ..setProperty('templateName'.toJS, templateName.toJS)
      ..setProperty('referenceEa'.toJS, referenceEa.toJS)
      ..setProperty('frameCount'.toJS, frameCount.toJS);

    w.postMessage(payload);
    final resp = await completer.future.timeout(
      const Duration(seconds: 6),
      onTimeout: () {
        _pendingTraj.remove(id);
        return JSObject()..setProperty('ok'.toJS, false.toJS);
      },
    );
    final ok = (resp.getProperty('ok'.toJS) as JSBoolean?)?.toDart ?? false;
    if (!ok) return null;

    final jsFrames = resp.getProperty('frames'.toJS) as JSArray?;
    final jsEnergy = resp.getProperty('energyProfile'.toJS) as JSArray?;
    final tsFrame = (resp.getProperty('tsFrame'.toJS) as JSNumber?)?.toDartInt ?? (frameCount ~/ 2);
    final sdf = (resp.getProperty('trajectorySdf'.toJS) as JSString?)?.toDart;

    final frames = jsFrames == null
        ? const <String>[]
        : [for (final f in jsFrames.toDart) (f as JSString).toDart];
    final energy = jsEnergy == null
        ? const <double>[]
        : [for (final e in jsEnergy.toDart) (e as JSNumber).toDartDouble];

    return {
      'frames': frames,
      'energyProfile': energy,
      'tsFrame': tsFrame,
      'trajectorySdf': sdf,
    };
  }

  static Future<int> initSearchWorker({
    String url = '../data/public_hot_index.json.gz',
    int? maxItems,
  }) async {
    final w = _ensureSearchWorker();
    if (w == null) return 0;
    final id = _nextId++;
    final completer = Completer<JSObject>();
    _pendingSearch[id] = completer;

    final payload = JSObject()
      ..setProperty('id'.toJS, id.toJS)
      ..setProperty('type'.toJS, 'init'.toJS)
      ..setProperty('url'.toJS, url.toJS);
    if (maxItems != null) {
      payload.setProperty('maxItems'.toJS, maxItems.toJS);
    }

    w.postMessage(payload);
    final resp = await completer.future.timeout(
      const Duration(seconds: 10),
      onTimeout: () {
        _pendingSearch.remove(id);
        return JSObject()..setProperty('ok'.toJS, false.toJS);
      },
    );
    final ok = (resp.getProperty('ok'.toJS) as JSBoolean?)?.toDart ?? false;
    if (!ok) return 0;
    return (resp.getProperty('count'.toJS) as JSNumber?)?.toDartInt ?? 0;
  }

  static Future<List<Map<String, dynamic>>?> searchHotIndex(
    String query, {
    int limit = 40,
  }) async {
    final w = _ensureSearchWorker();
    if (w == null) return null;
    final id = _nextId++;
    final completer = Completer<JSObject>();
    _pendingSearch[id] = completer;

    final payload = JSObject()
      ..setProperty('id'.toJS, id.toJS)
      ..setProperty('type'.toJS, 'search'.toJS)
      ..setProperty('query'.toJS, query.toJS)
      ..setProperty('limit'.toJS, limit.toJS);

    w.postMessage(payload);
    final resp = await completer.future.timeout(
      const Duration(seconds: 4),
      onTimeout: () {
        _pendingSearch.remove(id);
        return JSObject()..setProperty('ok'.toJS, false.toJS);
      },
    );
    final ok = (resp.getProperty('ok'.toJS) as JSBoolean?)?.toDart ?? false;
    if (!ok) return null;
    final arr = resp.getProperty('items'.toJS) as JSArray?;
    if (arr == null) return null;

    final out = <Map<String, dynamic>>[];
    for (final item in arr.toDart) {
      final obj = item as JSObject;
      out.add({
        'id': (obj.getProperty('id'.toJS) as JSString?)?.toDart ?? '',
        'name': (obj.getProperty('name'.toJS) as JSString?)?.toDart ??
            (obj.getProperty('n'.toJS) as JSString?)?.toDart ??
            '',
        'iupacName': (obj.getProperty('iupacName'.toJS) as JSString?)?.toDart ??
            (obj.getProperty('i'.toJS) as JSString?)?.toDart ??
            '',
        'category': (obj.getProperty('category'.toJS) as JSString?)?.toDart ??
            (obj.getProperty('c'.toJS) as JSString?)?.toDart ??
            '',
      });
    }
    return out;
  }
}
