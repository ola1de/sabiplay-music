import 'dart:convert';
import 'package:http/http.dart' as http;
import 'models.dart';

class LyricLine {
  final Duration time;
  final String text;
  final List<({Duration time, String word})> words;
  const LyricLine(this.time, this.text, [this.words = const []]);
}

class LyricsResult {
  final List<LyricLine> lines;
  final String plain;
  final String source; // embedded | sidecar | lrclib | manual
  final bool instrumental;
  const LyricsResult(this.lines, this.plain, this.source,
      {this.instrumental = false});
  bool get synced => lines.isNotEmpty;
  bool get isEmpty => lines.isEmpty && plain.trim().isEmpty && !instrumental;
  Map<String, dynamic> toJson() => {
        'plain': plain, 'source': source, 'instrumental': instrumental,
        'lines': lines
            .map((l) => {
                  't': l.time.inMilliseconds, 'x': l.text,
                  'w': l.words
                      .map((w) => {'t': w.time.inMilliseconds, 'x': w.word})
                      .toList()
                })
            .toList()
      };
  factory LyricsResult.fromJson(Map<String, dynamic> j) => LyricsResult(
        ((j['lines'] ?? []) as List).map((e) {
          final m = e as Map<String, dynamic>;
          return LyricLine(
              Duration(milliseconds: m['t'] as int), m['x'] as String,
              ((m['w'] ?? []) as List).map((w) {
                final wm = w as Map<String, dynamic>;
                return (
                  time: Duration(milliseconds: wm['t'] as int),
                  word: wm['x'] as String
                );
              }).toList());
        }).toList(),
        (j['plain'] ?? '') as String,
        (j['source'] ?? 'manual') as String,
        instrumental: j['instrumental'] == true,
      );
}

/// Parse LRC (line + enhanced word timestamps <mm:ss.xx>).
List<LyricLine> parseLrc(String text) {
  final lines = <LyricLine>[];
  final tagRe = RegExp(r'\[(\d+):(\d+(?:\.\d+)?)\]');
  final wordRe = RegExp(r'<(\d+):(\d+(?:\.\d+)?)>([^<]*)');
  for (final raw in text.split('\n')) {
    final tags = tagRe.allMatches(raw).toList();
    if (tags.isEmpty) continue;
    var body = raw.replaceAll(tagRe, '').trim();
    final words = <({Duration time, String word})>[];
    final wm = wordRe.allMatches(body).toList();
    if (wm.isNotEmpty) {
      for (final m in wm) {
        final w = m.group(3)!.trim();
        if (w.isNotEmpty) {
          words.add((time: _ts(m.group(1)!, m.group(2)!), word: w));
        }
      }
      body = body.replaceAll(RegExp(r'<\d+:\d+(?:\.\d+)?>'), '').trim();
    }
    for (final tag in tags) {
      lines.add(LyricLine(_ts(tag.group(1)!, tag.group(2)!), body, words));
    }
  }
  lines.sort((a, b) => a.time.compareTo(b.time));
  return lines;
}

Duration _ts(String min, String sec) => Duration(
    milliseconds:
        (int.parse(min) * 60 + double.parse(sec)) * 1000 ~/ 1);

String toLrc(List<LyricLine> lines) => lines.map((l) {
      final m = l.time.inMinutes.toString().padLeft(2, '0');
      final s = (l.time.inSeconds % 60).toString().padLeft(2, '0');
      final cs = ((l.time.inMilliseconds % 1000) ~/ 10).toString().padLeft(2, '0');
      return '[$m:$s.$cs]${l.text}';
    }).join('\n');

bool looksSynced(String text) =>
    RegExp(r'\[\d+:\d+').hasMatch(text);

LyricsResult fromText(String text, String source) {
  if (looksSynced(text)) {
    final lines = parseLrc(text);
    return LyricsResult(
        lines, lines.map((l) => l.text).join('\n'), source);
  }
  return LyricsResult(const [], text.trim(), source);
}

const _ua = 'SabiPlay Music v2.0.0 (https://github.com/ola1de/sabiplay-music)';

/// LRCLIB lookup: exact get first, then search with robust scoring.
Future<LyricsResult?> fetchLrclib(Track t) async {
  final headers = {'User-Agent': _ua};
  try {
    final uri = Uri.https('lrclib.net', '/api/get', {
      'track_name': t.title,
      'artist_name': t.artist,
      if (t.album.isNotEmpty && t.album != 'Unknown album')
        'album_name': t.album,
      if (t.durationMs > 0) 'duration': '${(t.durationMs / 1000).round()}',
    });
    final r = await http.get(uri, headers: headers)
        .timeout(const Duration(seconds: 12));
    if (r.statusCode == 200) {
      final res = _fromLrclibJson(jsonDecode(r.body) as Map<String, dynamic>);
      if (res != null) return res;
    }
  } catch (_) {}
  try {
    final uri = Uri.https('lrclib.net', '/api/search', {
      'track_name': cleanName(t.title),
      'artist_name': cleanName(t.artist),
    });
    final r = await http.get(uri, headers: headers)
        .timeout(const Duration(seconds: 12));
    if (r.statusCode != 200) return null;
    final list = (jsonDecode(r.body) as List).cast<Map<String, dynamic>>();
    Map<String, dynamic>? best;
    var bestScore = -1e9;
    for (final c in list) {
      var score = 0.0;
      if (cleanName('${c['trackName']}') == cleanName(t.title)) score += 40;
      if (cleanName('${c['artistName']}') == cleanName(t.artist)) score += 40;
      if (t.album.isNotEmpty &&
          cleanName('${c['albumName']}') == cleanName(t.album)) {
        score += 15;
      }
      final dur = (c['duration'] as num?)?.toDouble() ?? 0;
      if (t.durationMs > 0 && dur > 0) {
        final diff = (dur - t.durationMs / 1000).abs();
        if (diff <= 2) {
          score += 30;
        } else if (diff <= 5) {
          score += 12;
        } else {
          score -= diff;
        }
      }
      if (c['syncedLyrics'] != null) score += 10;
      if (score > bestScore) {
        bestScore = score;
        best = c;
      }
    }
    if (best == null || bestScore < 50) return null;
    return _fromLrclibJson(best);
  } catch (_) {
    return null;
  }
}

LyricsResult? _fromLrclibJson(Map<String, dynamic> j) {
  if (j['instrumental'] == true) {
    return const LyricsResult([], '', 'lrclib', instrumental: true);
  }
  final synced = j['syncedLyrics'] as String?;
  final plain = (j['plainLyrics'] as String?) ?? '';
  if (synced != null && synced.trim().isNotEmpty) {
    return LyricsResult(parseLrc(synced), plain, 'lrclib');
  }
  if (plain.trim().isNotEmpty) return LyricsResult(const [], plain, 'lrclib');
  return null;
}

/// Manual search choices for the lyrics picker.
Future<List<({String title, String artist, String album, int durationSec, LyricsResult result})>>
    searchLrclib(String query) async {
  try {
    final r = await http
        .get(Uri.https('lrclib.net', '/api/search', {'q': query}),
            headers: {'User-Agent': _ua})
        .timeout(const Duration(seconds: 12));
    if (r.statusCode != 200) return [];
    final out = <({String title, String artist, String album, int durationSec, LyricsResult result})>[];
    for (final e in (jsonDecode(r.body) as List).cast<Map<String, dynamic>>()) {
      final res = _fromLrclibJson(e);
      if (res == null) continue;
      out.add((
        title: '${e['trackName']}',
        artist: '${e['artistName']}',
        album: '${e['albumName']}',
        durationSec: ((e['duration'] as num?) ?? 0).round(),
        result: res
      ));
      if (out.length >= 20) break;
    }
    return out;
  } catch (_) {
    return [];
  }
}
