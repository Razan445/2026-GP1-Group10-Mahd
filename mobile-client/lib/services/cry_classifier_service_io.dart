import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:onnxruntime/onnxruntime.dart';

import 'cry_cause_classifier.dart';
import 'log_mel_extractor.dart';

/// Stage 2 Cry Cause Classifier backed by the final Lightweight 2D-CNN ONNX
/// model (`assets/models/mahd_cnn_fp32.onnx`) and `assets/models/mahd_metadata.json`.
///
/// Pipeline per 2.0-second (32,000-sample) mono 16 kHz audio window:
/// 1. Peak normalization (`x / max(|x|)`)
/// 2. Log-Mel spectrogram (`64 x 201`, `n_fft=512`, `hop_length=160`, Slaney)
/// 3. Per-band standardization using `mu` and `sd` from `mahd_metadata.json`
/// 4. ONNX Runtime inference (`logmel` `[1, 1, 64, 201]` -> `logits` `[1, 5]`)
/// 5. Softmax over logits -> class probability map
class CryClassifierService implements CryCauseClassifier {
  OrtSession? _session;
  LogMelExtractor? _extractor;
  List<String> _labels = const [];
  int _windowSamples = 32000;
  int _nMels = 64;
  int _nFrames = 201;

  static const String _modelAssetPath = 'assets/models/mahd_cnn_fp32.onnx';
  static const String _metaAssetPath = 'assets/models/mahd_metadata.json';
  static const String _inputName = 'logmel';

  @override
  int get windowSamples => _windowSamples;

  @override
  Future<void> init() async {
    if (_session != null) return;

    OrtEnv.instance.init();

    final metaStr = await rootBundle.loadString(_metaAssetPath);
    final meta = jsonDecode(metaStr) as Map<String, dynamic>;

    _labels = List<String>.from(meta['classes'] as List);
    final sr = (meta['sr'] as num?)?.toInt() ?? 16000;
    _windowSamples = (meta['win_samples'] as num?)?.toInt() ?? 32000;
    _nMels = (meta['n_mels'] as num?)?.toInt() ?? 64;
    _nFrames = (meta['n_frames'] as num?)?.toInt() ?? 201;
    final nFft = (meta['n_fft'] as num?)?.toInt() ?? 512;
    final hopLength = (meta['hop_length'] as num?)?.toInt() ?? 160;
    final mu = (meta['mu'] as List).map((e) => (e as num).toDouble()).toList();
    final sd = (meta['sd'] as List).map((e) => (e as num).toDouble()).toList();

    _extractor = LogMelExtractor(
      sampleRate: sr,
      windowSamples: _windowSamples,
      nMels: _nMels,
      nFrames: _nFrames,
      nFft: nFft,
      hopLength: hopLength,
      mu: mu,
      sd: sd,
    );

    final rawModel = await rootBundle.load(_modelAssetPath);
    final bytes = rawModel.buffer.asUint8List(
      rawModel.offsetInBytes,
      rawModel.lengthInBytes,
    );

    final sessionOptions = OrtSessionOptions();
    try {
      _session = OrtSession.fromBuffer(bytes, sessionOptions);
    } finally {
      sessionOptions.release();
    }
  }

  /// Classifies one 2.0-second (32,000-sample) mono 16 kHz audio window.
  @override
  Future<Map<String, double>> predict(Float32List audioWindow) async {
    final session = _session;
    final extractor = _extractor;
    if (session == null || extractor == null) {
      throw StateError('CryClassifierService is not initialized.');
    }

    // Peak normalization (matches `cause_windows` in Mahd_CNN2D_Model.ipynb).
    double maxAbs = 0.0;
    final len = min(audioWindow.length, _windowSamples);
    for (int i = 0; i < len; i++) {
      final v = audioWindow[i].abs();
      if (v > maxAbs) maxAbs = v;
    }

    final normalized = Float32List(_windowSamples);
    if (maxAbs > 1e-6) {
      for (int i = 0; i < len; i++) {
        normalized[i] = audioWindow[i] / maxAbs;
      }
    }

    // Compute standardized Log-Mel spectrogram [1, 1, 64, 201].
    final logMelTensorData = extractor.extract(normalized);

    final inputTensor = OrtValueTensor.createTensorWithDataList(
      logMelTensorData,
      [1, 1, _nMels, _nFrames],
    );
    final runOptions = OrtRunOptions();
    List<OrtValue?>? outputs;

    try {
      outputs = await session.runAsync(runOptions, {
        _inputName: inputTensor,
      });

      final rawLogits = _extractLogits(outputs?.first?.value);
      if (rawLogits.length != _labels.length) {
        throw StateError(
          'Classifier output length (${rawLogits.length}) does not match '
          'labels length (${_labels.length}).',
        );
      }

      final probs = softmaxLogits(rawLogits);
      return {
        for (int i = 0; i < _labels.length; i++) _labels[i]: probs[i],
      };
    } finally {
      inputTensor.release();
      runOptions.release();
      outputs?.forEach((e) => e?.release());
    }
  }

  static List<double> _extractLogits(Object? rawValue) {
    if (rawValue is List && rawValue.isNotEmpty) {
      final first = rawValue.first;
      if (first is List) {
        return first.map((e) => (e as num).toDouble()).toList(growable: false);
      }
      return rawValue.map((e) => (e as num).toDouble()).toList(growable: false);
    }
    throw StateError('Unexpected CNN ONNX output format: $rawValue');
  }

  @override
  void dispose() {
    _session?.release();
    _session = null;
    _extractor = null;
    // Do NOT call OrtEnv.instance.release(): shared with CryDetectionService.
  }
}
