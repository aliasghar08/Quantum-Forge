import 'dart:io' show gzip;
import 'dart:typed_data';

class GzipCodecHelper {
  GzipCodecHelper._();

  static Future<Uint8List> encode(Uint8List input) async {
    return Uint8List.fromList(gzip.encode(input));
  }

  static Future<Uint8List> decode(Uint8List input) async {
    if (input.length >= 2 && input[0] == 0x1f && input[1] == 0x8b) {
      return Uint8List.fromList(gzip.decode(input));
    }
    return input;
  }
}
