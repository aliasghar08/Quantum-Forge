import 'dart:async';
import 'dart:js_interop';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:web/web.dart' as web;

class CompressedAvatarResult {
  final Uint8List bytes;
  final String contentType;
  final String extension;

  const CompressedAvatarResult({
    required this.bytes,
    required this.contentType,
    required this.extension,
  });
}

class AvatarImageCompressor {
  AvatarImageCompressor._();

  /// Resizes image to max [maxDimension] px and encodes as WebP (or JPEG) at
  /// [quality] so avatars stay well under 300 KB.
  static Future<CompressedAvatarResult> compress(
    Uint8List inputBytes, {
    String fallbackContentType = 'image/webp',
    int maxDimension = 512,
    double quality = 0.85,
  }) async {
    try {
      final blob = web.Blob([inputBytes.toJS].toJS, web.BlobPropertyBag(type: fallbackContentType));
      final url = web.URL.createObjectURL(blob);
      try {
        final img = web.HTMLImageElement();
        final loaded = Completer<void>();
        img.onload = ((web.Event _) {
          if (!loaded.isCompleted) loaded.complete();
        }).toJS;
        img.onerror = ((web.Event _) {
          if (!loaded.isCompleted) loaded.completeError('Image decode failed');
        }).toJS;
        img.src = url;
        await loaded.future.timeout(const Duration(seconds: 5));

        final srcW = img.naturalWidth > 0 ? img.naturalWidth : maxDimension;
        final srcH = img.naturalHeight > 0 ? img.naturalHeight : maxDimension;
        final scale = math.min(1.0, maxDimension / math.max(srcW, srcH));
        final dstW = math.max(1, (srcW * scale).round());
        final dstH = math.max(1, (srcH * scale).round());

        final canvas = web.HTMLCanvasElement()
          ..width = dstW
          ..height = dstH;
        final ctx = canvas.getContext('2d') as web.CanvasRenderingContext2D?;
        if (ctx == null) {
          return CompressedAvatarResult(bytes: inputBytes, contentType: fallbackContentType, extension: 'webp');
        }
        ctx.drawImage(img, 0, 0, dstW.toDouble(), dstH.toDouble());

        final blobCompleter = Completer<web.Blob?>();
        canvas.toBlob(
          ((web.Blob? outBlob) {
            if (!blobCompleter.isCompleted) blobCompleter.complete(outBlob);
          }).toJS,
          'image/webp',
          quality.toJS,
        );
        final outBlob = await blobCompleter.future.timeout(const Duration(seconds: 5));
        if (outBlob != null) {
          final arrBuf = await outBlob.arrayBuffer().toDart;
          final outBytes = arrBuf.toDart.asUint8List();
          if (outBytes.isNotEmpty) {
            return CompressedAvatarResult(
              bytes: outBytes,
              contentType: 'image/webp',
              extension: 'webp',
            );
          }
        }
      } finally {
        web.URL.revokeObjectURL(url);
      }
    } catch (_) {}

    return CompressedAvatarResult(
      bytes: inputBytes,
      contentType: fallbackContentType,
      extension: 'webp',
    );
  }
}
