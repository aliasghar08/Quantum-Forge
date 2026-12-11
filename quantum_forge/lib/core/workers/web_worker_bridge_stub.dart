/// Non-Web / `flutter test` VM stub for Web Workers.
class WebWorkerBridge {
  WebWorkerBridge._();

  static bool get isSupported => false;

  static Future<Map<String, dynamic>?> computeTrajectory({
    required String reactantXyz,
    required String productXyz,
    required String templateName,
    required double referenceEa,
    required int frameCount,
  }) async =>
      null;

  static Future<int> initSearchWorker({
    String url = '../data/public_hot_index.json.gz',
    int? maxItems,
  }) async =>
      0;

  static Future<List<Map<String, dynamic>>?> searchHotIndex(
    String query, {
    int limit = 40,
  }) async =>
      null;
}
