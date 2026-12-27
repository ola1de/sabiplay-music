/// LRC synced-lyrics parsing (pure, unit-tested).
class WordTiming {
  final Duration time;
  final String word;
  const WordTiming(this.time, this.word);
}

class LyricLine {
  final Duration time;
  final String text;
  final List<WordTiming> words;
  const LyricLine(this.time, this.text, [this.words = const []]);
  bool get hasWordSync => words.length > 1;
}

class LyricsResult {
  final List<LyricLine> synced;
  final String? plain;
  final String source;
  const LyricsResult({this.synced = const [], this.plain, this.source = 'LRCLIB'});
  bool get hasSynced => synced.isNotEmpty;
  bool get isEmpty => synced.isEmpty && (plain == null || plain!.trim().isEmpty);
}

/// Parse LRC text like `[01:23.45]line` (multiple timestamps per line allowed).
List<LyricLine> parseLrc(String lrc) {
  final out = <LyricLine>[];
  final re = RegExp(r'\[(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?\]');
  for (final raw in lrc.split('\n')) {
    final matches = re.allMatches(raw).toList();
    if (matches.isEmpty) continue;
    var text = raw.replaceAll(re, '').trim();
    // Enhanced LRC word timings: <mm:ss.xx>word
    final wordRe = RegExp(r'<(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?>([^<]*)');
    final words = <WordTiming>[];
    for (final wm in wordRe.allMatches(text)) {
      var frac = wm.group(3) ?? '0';
      while (frac.length < 3) {
        frac = '${frac}0';
      }
      words.add(WordTiming(
        Duration(
            minutes: int.parse(wm.group(1)!),
            seconds: int.parse(wm.group(2)!),
            milliseconds: int.parse(frac.substring(0, 3))),
        wm.group(4)!.trim(),
      ));
    }
    if (words.isNotEmpty) {
      text = words.map((w) => w.word).join(' ');
    }
    for (final m in matches) {
      final min = int.parse(m.group(1)!);
      final sec = int.parse(m.group(2)!);
      var frac = m.group(3) ?? '0';
      // Normalise fraction to milliseconds: .5 -> 500, .45 -> 450, .456 -> 456
      while (frac.length < 3) {
        frac = '${frac}0';
      }
      final ms = int.parse(frac.substring(0, 3));
      out.add(LyricLine(
        Duration(minutes: min, seconds: sec, milliseconds: ms),
        text,
        words,
      ));
    }
  }
  out.sort((a, b) => a.time.compareTo(b.time));
  return out;
}

/// Index of the lyric line active at [pos] (-1 before the first line).
int activeLyricIndex(List<LyricLine> lines, Duration pos) {
  var lo = 0, hi = lines.length - 1, ans = -1;
  while (lo <= hi) {
    final mid = (lo + hi) ~/ 2;
    if (lines[mid].time <= pos) {
      ans = mid;
      lo = mid + 1;
    } else {
      hi = mid - 1;
    }
  }
  return ans;
}
