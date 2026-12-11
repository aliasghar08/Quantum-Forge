import 'dart:typed_data';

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

  static Future<CompressedAvatarResult> compress(
    Uint8List inputBytes, {
    String fallbackContentType = 'image/webp',
    int maxDimension = 512,
    double quality = 0.85,
  }) async {
    return CompressedAvatarResult(
      bytes: inputBytes,
      contentType: fallbackContentType,
      extension: fallbackContentType.contains('png') ? 'png' : 'webp',
    );
  }
}
