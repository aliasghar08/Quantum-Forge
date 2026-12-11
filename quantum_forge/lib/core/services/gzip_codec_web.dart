import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

@JS('CompressionStream')
external JSFunction? get _compressionStreamCtor;

@JS('DecompressionStream')
external JSFunction? get _decompressionStreamCtor;

@JS('Response')
external JSFunction get _responseCtor;

class GzipCodecHelper {
  GzipCodecHelper._();

  static Future<Uint8List> encode(Uint8List input) async {
    if (_compressionStreamCtor == null) return input;
    try {
      final resp = _responseCtor.callAsConstructor<JSObject>(input.toJS);
      final body = resp.getProperty('body'.toJS) as JSObject;
      final stream = _compressionStreamCtor!.callAsConstructor<JSObject>('gzip'.toJS);
      final compressed = body.callMethod('pipeThrough'.toJS, stream) as JSObject;
      final outResp = _responseCtor.callAsConstructor<JSObject>(compressed);
      final buf = await (outResp.callMethod('arrayBuffer'.toJS) as JSPromise<JSArrayBuffer>).toDart;
      return buf.toDart.asUint8List();
    } catch (_) {
      return input;
    }
  }

  static Future<Uint8List> decode(Uint8List input) async {
    if (input.length < 2 || input[0] != 0x1f || input[1] != 0x8b) {
      return input;
    }
    if (_decompressionStreamCtor == null) return input;
    try {
      final resp = _responseCtor.callAsConstructor<JSObject>(input.toJS);
      final body = resp.getProperty('body'.toJS) as JSObject;
      final stream = _decompressionStreamCtor!.callAsConstructor<JSObject>('gzip'.toJS);
      final decompressed = body.callMethod('pipeThrough'.toJS, stream) as JSObject;
      final outResp = _responseCtor.callAsConstructor<JSObject>(decompressed);
      final buf = await (outResp.callMethod('arrayBuffer'.toJS) as JSPromise<JSArrayBuffer>).toDart;
      return buf.toDart.asUint8List();
    } catch (_) {
      return input;
    }
  }
}
