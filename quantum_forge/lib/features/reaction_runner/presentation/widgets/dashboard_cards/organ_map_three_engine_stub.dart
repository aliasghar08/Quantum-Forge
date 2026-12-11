import 'package:flutter/foundation.dart';

/// Non-web stub for OrganMapThreeBridge so `flutter test` runs deterministically.
class OrganMapThreeBridge {
  static const String viewType = 'quantum-forge-organ-map-3d';

  static bool get isSupported => false;
  static void ensureViewFactory() {}
  static OrganMapThreeBridge? forView(int viewId) => null;

  ValueChanged<int>? onOrganSelected;

  void setRenderMode(String mode) {}
  void setCutawayDepth(double depth) {}
  void setShowTags(bool show) {}
  void focusOrgan(int organIndex) {}
  void zoomBy(double factor) {}
  void resetCamera() {}
  void setCameraPreset(String preset) {}
  void setTimeScale(double speed) {}
  void setPaused(bool paused) {}
  void setCyclePhase(double phase) {}
  void updateTwinState(Map<String, dynamic> state) {}
  void handleResize() {}
  void dispose() {}
}
