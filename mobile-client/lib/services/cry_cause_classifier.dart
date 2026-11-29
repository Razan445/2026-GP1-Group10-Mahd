import 'dart:typed_data';

/// Abstract contract for Stage 2 Cry Cause Classification models.
///
/// Backed by the Lightweight 2D-CNN (`CryClassifierService` loading
/// `mahd_cnn_fp32.onnx`). Any future classifier can implement this interface
/// and swap cleanly in `CryMonitoringPipeline`.
abstract class CryCauseClassifier {
  /// Expected mono 16 kHz audio window length in samples (2.0 s = 32,000).
  int get windowSamples;

  /// Loads model weights and metadata into memory.
  Future<void> init();

  /// Predicts class probabilities (Softmax in [0, 1]) for one audio window.
  Future<Map<String, double>> predict(Float32List audioWindow);

  /// Releases model session resources.
  void dispose();
}
