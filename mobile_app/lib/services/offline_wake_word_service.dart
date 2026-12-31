import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

export 'offline_wake_word_service_web.dart'
    if (dart.library.io) 'offline_wake_word_service_io.dart';


/// Matches unboosted phoneme token sequences emitted by the bilingual ZH/EN
/// Sherpa-ONNX transducer for Vietnamese & English calls of "PTK", "Kiet", and "SOS".
/// Returns `'SOS'`, `'KIET'`, `'PTK'`, or `null` when no wake phrase matches.
String? matchWakeTokens(List<String> tokens, {bool isPause = false}) {
  if (tokens.isEmpty) return null;

  bool containsSeq(List<String> pat) {
    if (tokens.length < pat.length) return false;
    for (var s = 0; s <= tokens.length - pat.length; s++) {
      var ok = true;
      for (var j = 0; j < pat.length; j++) {
        if (tokens[s + j] != pat[j]) {
          ok = false;
          break;
        }
      }
      if (ok) return true;
    }
    return false;
  }

  const sosPatterns = <List<String>>[
    ['EH1', 'S', 'OW1', 'EH1', 'S'],
    ['EH1', 'S', 'OW1', 'S'],
    ['EH1', 'S', 'OW1', 'EH0', 'S'],
    ['K', 'UW1', 'T', 'OW1', 'IY0'],
    ['K', 'AH1', 'P', 'K', 'UW1'],
  ];
  for (final pat in sosPatterns) {
    if (containsSeq(pat)) return 'SOS';
  }

  const kietPatterns = <List<String>>[
    ['G', 'IH1', 'T'],
    ['G', 'EH1', 'T'],
    ['G', 'IY1', 'T'],
    ['G', 'IH0', 'T'],
    ['G', 'EH0', 'T'],
    ['K', 'IY1', 'T'],
    ['K', 'IH1', 'T'],
    ['K', 'EH1', 'T'],
    ['K', 'EY1', 'T'],
    ['K', 'IY1', 'EH1', 'T'],
    ['G', 'IY1', 'EH1', 'T'],
    ['g', 'ěi', 'é'],
    ['g', 'ěi', 'à'],
    ['n', 'ǎ', 'g', 'ěi'],
    ['AY1', 'N', 'G', 'IH1', 'T'],
    ['AY1', 'M', 'G', 'EH1', 'T'],
    ['HH', 'AY1', 'G', 'EH1', 'T'],
    ['OW1', 'P', 'AH0', 'G', 'EH1', 'T'],
    ['OW1', 'K', 'EY1', 'G', 'IH1', 'T'],
  ];
  for (final pat in kietPatterns) {
    if (containsSeq(pat)) return 'KIET';
  }
  if (isPause && tokens.length <= 4) {
    final joined = tokens.join(' ');
    if (joined == 'g ěi' || joined == 'g ěi ā' || joined == 'n à g è') {
      return 'KIET';
    }
  }

  const ptkPatterns = <List<String>>[
    ['B', 'IY1', 'D', 'IY1', 'G', 'EY1'],
    ['P', 'IY1', 'T', 'IY1', 'K', 'EY1'],
    ['B', 'IY1', 'T', 'IY1', 'K', 'EY1'],
    ['B', 'IY1', 'D', 'IY1', 'K', 'EY1'],
    ['P', 'IY1', 'D', 'IY1', 'G', 'EY1'],
    ['B', 'IY1', 'D', 'IH0', 'G', 'AA1'],
    ['DH', 'EY1', 'DH', 'EY1', 'G', 'AA1'],
    ['DH', 'EY1', 'D', 'EY1', 'G', 'AA1'],
    ['M', 'EY1', 'D', 'IY0', 'G', 'AA1'],
    ['m', 'ù', 'd', 'ōu', 'd', 'ā'],
    ['b', 'ù', 'd', 'ōu', 'd', 'ā'],
    ['m', 'ǒu', 'd', 'e', 'g', 'ē'],
    ['m', 'ù', 'd', 'é', 'g', 'ōu'],
    ['m', 'ò', 'd', 'é', 'd', 'ā'],
    ['b', 'ù', 'd', 'é', 'b', 'ā'],
    ['n', 'ǐ', 'd', 'e', 'g', 'āi'],
    ['n', 'ǐ', 'd', 'ì', 'd', 'á'],
  ];
  for (final pat in ptkPatterns) {
    if (containsSeq(pat)) return 'PTK';
  }
  if (isPause && tokens.length <= 4) {
    final joined = tokens.join(' ');
    if (joined == 'B IY1 D IY1' || joined == 'h ēi d e') {
      return 'PTK';
    }
  }

  return null;
}

/// Steady sliding-window AGC that preserves normal speech at unity gain (1.0)
/// while gently boosting distant/quiet voices without distorting syllable edges.
class WakeAgcState {
  WakeAgcState({this.speechPeak = 0.14});

  double speechPeak;
  double gain = 1.0;

  void reset({double initialPeak = 0.14}) {
    speechPeak = initialPeak;
    gain = 1.0;
  }

  double apply(Float32List samples, double chunkPeak) {
    if (chunkPeak > 0.015) {
      speechPeak = chunkPeak > speechPeak
          ? (0.25 * speechPeak + 0.75 * chunkPeak)
          : (0.90 * speechPeak + 0.10 * chunkPeak);
    }
    final desired = (speechPeak > 0.012 && speechPeak < 0.16)
        ? math.min(3.5, 0.34 / speechPeak)
        : 1.0;
    gain = desired < gain ? math.max(1.0, desired) : (0.80 * gain + 0.20 * desired);
    if (chunkPeak > 0 && chunkPeak * gain > 0.88) {
      gain = math.max(1.0, 0.88 / chunkPeak);
    }
    if (gain > 1.01) {
      for (var i = 0; i < samples.length; i++) {
        samples[i] = (samples[i] * gain).clamp(-1.0, 1.0);
      }
    }
    return gain;
  }
}
