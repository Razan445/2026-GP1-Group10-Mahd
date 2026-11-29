import 'dart:math' as math;
import 'dart:typed_data';

/// Pure-Dart Log-Mel spectrogram extractor matching `Mahd_CNN2D_Model.ipynb`:
///
/// ```python
/// LOGMEL = dict(
///   sr=16000, n_fft=512, win_length=512, hop_length=160,
///   window="hann", center=True, pad_mode="constant",
///   power=2.0, n_mels=64, fmin=0.0, fmax=8000.0,
///   htk=False, norm="slaney",
/// )
/// DB = dict(ref=1.0, amin=1e-10, top_db=None)
/// ```
///
/// Output layout is row-major `[1, 1, nMels, nFrames]` (64 x 201 = 12,864 floats),
/// standardized per mel band via `(logMelDb[m, t] - mu[m]) / sd[m]`.
class LogMelExtractor {
  LogMelExtractor({
    required this.sampleRate,
    required this.windowSamples,
    required this.nMels,
    required this.nFrames,
    required this.nFft,
    required this.hopLength,
    required this.mu,
    required this.sd,
    this.fMin = 0.0,
    double? fMax,
  })  : fMax = fMax ?? (sampleRate / 2.0),
        assert(nFft > 0 && (nFft & (nFft - 1)) == 0, 'nFft must be power of 2'),
        assert(mu.length == nMels && sd.length == nMels) {
    _hannWindow = _buildPeriodicHann(nFft);
    _bitReverse = _buildBitReverseTable(nFft);
    _cosTable = Float64List(nFft ~/ 2);
    _sinTable = Float64List(nFft ~/ 2);
    for (int i = 0; i < nFft ~/ 2; i++) {
      final angle = -2.0 * math.pi * i / nFft;
      _cosTable[i] = math.cos(angle);
      _sinTable[i] = math.sin(angle);
    }
    _melFilterbank = _buildSlaneyMelFilterbank(
      sampleRate: sampleRate,
      nFft: nFft,
      nMels: nMels,
      fMin: fMin,
      fMax: this.fMax,
    );
  }

  final int sampleRate;
  final int windowSamples;
  final int nMels;
  final int nFrames;
  final int nFft;
  final int hopLength;
  final double fMin;
  final double fMax;
  final List<double> mu;
  final List<double> sd;

  late final Float64List _hannWindow;
  late final Int32List _bitReverse;
  late final Float64List _cosTable;
  late final Float64List _sinTable;

  /// Flattened `[nMels, nBins]` Slaney mel filterbank (`nBins = nFft ~/ 2 + 1`).
  late final Float64List _melFilterbank;

  static const double _amin = 1e-10;
  static const double _invLn10 = 1.0 / math.ln10;

  /// Extracts standardized `[1, 1, nMels, nFrames]` float32 tensor from one
  /// 2.0-second (32,000-sample) peak-normalized mono float32 audio window.
  Float32List extract(Float32List audioWindow) {
    final pad = nFft ~/ 2; // center=True, pad_mode="constant" (zero padding)
    final paddedLen = windowSamples + 2 * pad;
    final padded = Float64List(paddedLen);

    final copyLen = math.min(audioWindow.length, windowSamples);
    for (int i = 0; i < copyLen; i++) {
      padded[pad + i] = audioWindow[i];
    }

    final nBins = nFft ~/ 2 + 1;
    final real = Float64List(nFft);
    final imag = Float64List(nFft);
    final power = Float64List(nBins);
    final output = Float32List(nMels * nFrames);

    for (int frame = 0; frame < nFrames; frame++) {
      final start = frame * hopLength;

      // Apply periodic Hann window and copy into FFT buffers.
      for (int i = 0; i < nFft; i++) {
        final idx = start + i;
        final sample = idx < paddedLen ? padded[idx] : 0.0;
        real[i] = sample * _hannWindow[i];
        imag[i] = 0.0;
      }

      _fftInPlace(real, imag);

      for (int k = 0; k < nBins; k++) {
        final r = real[k];
        final im = imag[k];
        power[k] = r * r + im * im;
      }

      // Mel filterbank projection + power_to_db(ref=1.0, amin=1e-10, top_db=None)
      // + per-band standardization (db - mu[m]) / sd[m].
      for (int m = 0; m < nMels; m++) {
        final rowOffset = m * nBins;
        double melEnergy = 0.0;
        for (int k = 0; k < nBins; k++) {
          final w = _melFilterbank[rowOffset + k];
          if (w != 0.0) {
            melEnergy += w * power[k];
          }
        }
        final clamped = melEnergy > _amin ? melEnergy : _amin;
        final db = 10.0 * math.log(clamped) * _invLn10;
        output[m * nFrames + frame] = ((db - mu[m]) / sd[m]).toDouble();
      }
    }

    return output;
  }

  void _fftInPlace(Float64List real, Float64List imag) {
    final n = nFft;
    for (int i = 0; i < n; i++) {
      final j = _bitReverse[i];
      if (j > i) {
        final tr = real[i];
        real[i] = real[j];
        real[j] = tr;
        final ti = imag[i];
        imag[i] = imag[j];
        imag[j] = ti;
      }
    }

    for (int size = 2; size <= n; size <<= 1) {
      final halfSize = size >> 1;
      final tableStep = n ~/ size;
      for (int i = 0; i < n; i += size) {
        for (int j = 0; j < halfSize; j++) {
          final k = j * tableStep;
          final cos = _cosTable[k];
          final sin = _sinTable[k];
          final evenIdx = i + j;
          final oddIdx = evenIdx + halfSize;

          final tReal = cos * real[oddIdx] - sin * imag[oddIdx];
          final tImag = sin * real[oddIdx] + cos * imag[oddIdx];

          real[oddIdx] = real[evenIdx] - tReal;
          imag[oddIdx] = imag[evenIdx] - tImag;
          real[evenIdx] += tReal;
          imag[evenIdx] += tImag;
        }
      }
    }
  }

  static Float64List _buildPeriodicHann(int length) {
    final win = Float64List(length);
    for (int i = 0; i < length; i++) {
      win[i] = 0.5 - 0.5 * math.cos(2.0 * math.pi * i / length);
    }
    return win;
  }

  static Int32List _buildBitReverseTable(int n) {
    final bits = (math.log(n) / math.ln2).round();
    final table = Int32List(n);
    for (int i = 0; i < n; i++) {
      int x = i;
      int r = 0;
      for (int b = 0; b < bits; b++) {
        r = (r << 1) | (x & 1);
        x >>= 1;
      }
      table[i] = r;
    }
    return table;
  }

  /// Exact `librosa.filters.mel(..., htk=False, norm='slaney')`.
  static Float64List _buildSlaneyMelFilterbank({
    required int sampleRate,
    required int nFft,
    required int nMels,
    required double fMin,
    required double fMax,
  }) {
    final nBins = nFft ~/ 2 + 1;
    final weights = Float64List(nMels * nBins);

    final fftFreqs = Float64List(nBins);
    for (int k = 0; k < nBins; k++) {
      fftFreqs[k] = k * sampleRate / nFft;
    }

    final minMel = _hzToMelSlaney(fMin);
    final maxMel = _hzToMelSlaney(fMax);

    final melPoints = Float64List(nMels + 2);
    for (int i = 0; i < nMels + 2; i++) {
      final mel = minMel + (maxMel - minMel) * i / (nMels + 1);
      melPoints[i] = _melToHzSlaney(mel);
    }

    for (int m = 0; m < nMels; m++) {
      final fLeft = melPoints[m];
      final fCenter = melPoints[m + 1];
      final fRight = melPoints[m + 2];

      final denomLeft = fCenter - fLeft;
      final denomRight = fRight - fCenter;
      final enorm = 2.0 / (fRight - fLeft); // Slaney area normalization
      final rowOffset = m * nBins;

      for (int k = 0; k < nBins; k++) {
        final freq = fftFreqs[k];
        final lower = denomLeft > 0 ? (freq - fLeft) / denomLeft : 0.0;
        final upper = denomRight > 0 ? (fRight - freq) / denomRight : 0.0;
        final tri = math.max(0.0, math.min(lower, upper));
        weights[rowOffset + k] = tri * enorm;
      }
    }

    return weights;
  }

  static const double _fSp = 200.0 / 3.0;
  static const double _minLogHz = 1000.0;
  static const double _minLogMel = _minLogHz / _fSp; // 15.0
  static final double _logStep = math.log(6.4) / 27.0;

  static double _hzToMelSlaney(double hz) {
    if (hz >= _minLogHz) {
      return _minLogMel + math.log(hz / _minLogHz) / _logStep;
    }
    return hz / _fSp;
  }

  static double _melToHzSlaney(double mel) {
    if (mel >= _minLogMel) {
      return _minLogHz * math.exp(_logStep * (mel - _minLogMel));
    }
    return mel * _fSp;
  }
}

/// Numerically stable Softmax converting raw model logits into probabilities in [0, 1].
List<double> softmaxLogits(List<double> logits) {
  if (logits.isEmpty) return const <double>[];

  double maxVal = logits.first;
  for (final v in logits) {
    if (v > maxVal) maxVal = v;
  }

  final exps = List<double>.filled(logits.length, 0.0);
  double sum = 0.0;
  for (int i = 0; i < logits.length; i++) {
    final e = math.exp(logits[i] - maxVal);
    exps[i] = e;
    sum += e;
  }

  if (sum <= 0.0 || !sum.isFinite) {
    final uniform = 1.0 / logits.length;
    return List<double>.filled(logits.length, uniform);
  }

  for (int i = 0; i < exps.length; i++) {
    exps[i] /= sum;
  }
  return exps;
}
