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


const _ua = 'SabiPlay Music v2.0.1 (https://github.com/ola1de/sabiplay-music)';

/// A cleaned (title, artist) guess for a track. Artist may be '' when the
/// file genuinely carries no usable artist (title-only matching then).
typedef LyricsIdentity = ({String title, String artist});

const _junkWords = {
  'official', 'audio', 'video', 'lyric', 'lyrics', 'visualizer',
  'visualiser', 'remaster', 'remastered', 'explicit', 'clean', 'hd', 'hq',
  '4k', 'mv', 'music', 'song', 'mp3', 'download', 'free', 'prod', 'produced',
  'beat', 'instrumental', 'karaoke', 'sped', 'slowed', 'reverb', 'nightcore',
  'bass', 'boosted', 'tiktok', 'version', 'edit', 'radio',
};

bool isUnknownArtist(String s) {
  final c = cleanName(s);
  return c.isEmpty ||
      c == 'unknown artist' ||
      c == 'unknown' ||
      c == 'various artists' ||
      c == 'various artist' ||
      c == 'va' ||
      c == 'no artist';
}

bool isUnknownAlbum(String s) {
  final c = cleanName(s);
  return c.isEmpty || c == 'unknown album' || c == 'unknown' || c == 'single';
}

/// Strip download-site / YouTube-style junk from a title or artist string,
/// keeping display casing: "(Official Audio)", "[Lyrics]", "feat. X",
/// "prod. by Y", "| JustNaija.com", leading track numbers, underscores…
String cleanDisplay(String s) {
  var out = s.replaceAll('_', ' ').trim();
  // Site suffixes: "Title | JustNaija.com", "Title - Naijaloaded"
  out = out.replaceAll(
      RegExp(r'\s*[|•·]\s*[^\s|•·]+\.(com|net|org|ng|co|io)\b.*$',
          caseSensitive: false),
      '');
  out = out.replaceAll(
      RegExp(r'\s*-\s*(naijaloaded|justnaija|tooxclusive|notjustok|'
          r'hulkshare|audiomack|youtube|spotify|boomplay|mdundo).*$',
          caseSensitive: false),
      '');
  // Bracketed segments that are junk or featuring credits.
  out = out.replaceAllMapped(RegExp(r'[\(\[]([^\)\]]*)[\)\]]'), (m) {
    final inner = m.group(1)!.toLowerCase();
    final words = inner.split(RegExp(r'[^a-z0-9]+')).where((w) => w.isNotEmpty);
    final junk = words.any(_junkWords.contains) ||
        RegExp(r'\b(feat|ft|featuring|prod|with)\b').hasMatch(inner);
    return junk ? ' ' : ' ${m.group(1)} ';
  });
  // Unbracketed featuring / producer credits run to the end.
  out = out.replaceAll(
      RegExp(r'\s+\b(feat|ft|featuring)\b\.?\s+.*$', caseSensitive: false),
      '');
  out = out.replaceAll(
      RegExp(r'\s*[\(\[]?\s*\bprod(uce[rd])?\b\.?\s*(by\s+)?.*$',
          caseSensitive: false),
      '');
  // Trailing junk phrases: "Infinity Official Audio", "Rush Lyrics Video"
  out = out.replaceAll(
      RegExp(
          r'[\s\-–—]+(official\s+)?(audio|video|lyrics?(\s+video)?|'
          r'visualizer|visualiser|music\s+video|hd|hq|4k|mp3|'
          r'remaster(ed)?(\s+\d{4})?|explicit|clean\s+version)\s*$',
          caseSensitive: false),
      '');
  // Leading track numbers: "01. Infinity", "03 - Infinity"
  out = out.replaceAll(RegExp(r'^\s*\d{1,3}\s*[\.\)\-–—]\s+'), '');
  out = out.replaceAll(RegExp(r'\s+'), ' ').trim();
  out = out.replaceAll(RegExp(r'^[\s\-–—|•·]+|[\s\-–—|•·]+$'), '');
  return out;
}

String cleanTitle(String s) => cleanDisplay(s);

String cleanArtist(String s) {
  if (isUnknownArtist(s)) return '';
  var out = cleanDisplay(s);
  // "Olamide, Omah Lay" / "Olamide & Omah Lay" / "Olamide x Omah Lay":
  // primary artist matches LRCLIB best; full string kept as a variant too.
  return out;
}

String _primaryArtist(String artist) {
  final parts = artist.split(RegExp(r'\s*(,|&|\bx\b|\band\b)\s*',
      caseSensitive: false));
  return parts.isEmpty ? artist : parts.first.trim();
}

/// Parse "Artist - Title" (or "Title - Artist") out of a file name.
LyricsIdentity? parseFilenameIdentity(String? path) {
  if (path == null || path.isEmpty) return null;
  var name = path.replaceAll('\\', '/').split('/').last;
  final dot = name.lastIndexOf('.');
  if (dot > 0) name = name.substring(0, dot);
  name = cleanDisplay(name);
  final parts = name.split(RegExp(r'\s+[-–—]\s+'));
  if (parts.length >= 2) {
    final first = cleanArtist(parts.first);
    final rest = cleanTitle(parts.sublist(1).join(' - '));
    if (first.isNotEmpty && rest.isNotEmpty) {
      return (title: rest, artist: first);
    }
  }
  if (name.isNotEmpty) return (title: cleanTitle(name), artist: '');
  return null;
}

/// Ordered, de-duplicated identity guesses for [t], best first.
List<LyricsIdentity> lyricsIdentities(Track t) {
  final out = <LyricsIdentity>[];
  final seen = <String>{};
  void add(String title, String artist) {
    final ti = cleanTitle(title);
    final ar = cleanArtist(artist);
    if (ti.isEmpty) return;
    final key = '${cleanName(ti)}|${cleanName(ar)}';
    if (seen.add(key)) out.add((title: ti, artist: ar));
  }

  // Title itself may be "Artist - Title" (common in downloads). When the
  // artist tag is unknown, that parse outranks the raw combined title.
  final inTitle = parseFilenameIdentity(t.title);
  if (isUnknownArtist(t.artist) &&
      inTitle != null &&
      inTitle.artist.isNotEmpty) {
    add(inTitle.title, inTitle.artist);
  }
  add(t.title, t.artist);
  add(t.title, _primaryArtist(cleanArtist(t.artist)));
  if (t.albumArtist.isNotEmpty) add(t.title, t.albumArtist);
  if (inTitle != null && inTitle.artist.isNotEmpty) {
    add(inTitle.title, inTitle.artist);
    // …or "Title - Artist".
    add(inTitle.artist, inTitle.title);
  }
  final fromFile = parseFilenameIdentity(t.path);
  if (fromFile != null) {
    add(fromFile.title, fromFile.artist);
    if (fromFile.artist.isNotEmpty) add(fromFile.artist, fromFile.title);
    if (fromFile.artist.isEmpty && !isUnknownArtist(t.artist)) {
      add(fromFile.title, t.artist);
    }
  }
  // Last resort: title only (duration scoring guards the match).
  add(t.title, '');
  if (fromFile != null) add(fromFile.title, '');
  return out;
}

/// Best-guess identity for pre-filling the tag editor.
LyricsIdentity bestGuessIdentity(Track t) {
  final ids = lyricsIdentities(t);
  for (final id in ids) {
    if (id.artist.isNotEmpty) return id;
  }
  return ids.isEmpty
      ? (title: t.title, artist: isUnknownArtist(t.artist) ? '' : t.artist)
      : ids.first;
}

double _tokenOverlap(String a, String b) {
  final ta = cleanName(a).split(' ').where((w) => w.isNotEmpty).toSet();
  final tb = cleanName(b).split(' ').where((w) => w.isNotEmpty).toSet();
  if (ta.isEmpty || tb.isEmpty) return 0;
  return ta.intersection(tb).length / ta.union(tb).length;
}

/// Score an LRCLIB candidate against the track. Exported for tests.
double scoreLrclibCandidate(
    Map<String, dynamic> c, Track t, List<LyricsIdentity> identities) {
  final cTitle = '${c['trackName'] ?? ''}';
  final cArtist = '${c['artistName'] ?? ''}';
  var titleScore = 0.0, artistScore = 0.0;
  for (final id in identities) {
    if (cleanName(cleanTitle(cTitle)) == cleanName(id.title)) {
      titleScore = titleScore < 50 ? 50 : titleScore;
    } else {
      final ov = _tokenOverlap(cleanTitle(cTitle), id.title) * 42;
      if (ov > titleScore) titleScore = ov;
    }
    if (id.artist.isNotEmpty) {
      if (cleanName(cleanArtist(cArtist)) == cleanName(id.artist) ||
          cleanName(_primaryArtist(cleanArtist(cArtist))) ==
              cleanName(_primaryArtist(id.artist))) {
        artistScore = artistScore < 40 ? 40 : artistScore;
      } else {
        final ov = _tokenOverlap(cleanArtist(cArtist), id.artist) * 34;
        if (ov > artistScore) artistScore = ov;
      }
    }
  }
  var score = titleScore + artistScore;
  if (!isUnknownAlbum(t.album) &&
      cleanName('${c['albumName'] ?? ''}') == cleanName(t.album)) {
    score += 10;
  }
  final dur = (c['duration'] as num?)?.toDouble() ?? 0;
  if (t.durationMs > 0 && dur > 0) {
    final diff = (dur - t.durationMs / 1000).abs();
    if (diff <= 2) {
      score += 30;
    } else if (diff <= 5) {
      score += 18;
    } else if (diff <= 10) {
      score += 6;
    } else if (diff > 20) {
      score -= 25;
    } else {
      score -= diff;
    }
  }
  if ((c['syncedLyrics'] as String?)?.trim().isNotEmpty ?? false) {
    score += 12;
  } else if ((c['plainLyrics'] as String?)?.trim().isNotEmpty ?? false) {
    score += 3;
  }
  if (c['instrumental'] == true) score += 3;
  return score;
}

bool _acceptable(double score, Map<String, dynamic> c, Track t,
    List<LyricsIdentity> identities) {
  final cTitle = cleanName(cleanTitle('${c['trackName'] ?? ''}'));
  final titleExact = identities.any((id) => cleanName(id.title) == cTitle);
  final artistKnown = identities.any((id) => id.artist.isNotEmpty);
  final dur = (c['duration'] as num?)?.toDouble() ?? 0;
  final durDiff = (t.durationMs > 0 && dur > 0)
      ? (dur - t.durationMs / 1000).abs()
      : null;
  if (!artistKnown) {
    // Title-only: exact title + close duration, or we risk wrong-song lyrics.
    return titleExact && durDiff != null && durDiff <= 5 && score >= 70;
  }
  if (titleExact && score >= 62) return true;
  return score >= 85 && (durDiff == null || durDiff <= 10);
}

class LyricsFetchOutcome {
  final LyricsResult? result;

  /// True when every request failed at network level (offline/timeout/5xx),
  /// so the caller must NOT cache a permanent "not found".
  final bool networkError;
  const LyricsFetchOutcome(this.result, {this.networkError = false});
}

/// LRCLIB cascade: exact get (album/duration optional) → search variants →
/// free-text search → title-only search, all candidates scored together.
Future<LyricsFetchOutcome> fetchLrclibOutcome(Track t,
    {http.Client? client}) async {
  final own = client == null;
  final httpClient = client ?? http.Client();
  var sawResponse = false;
  var networkError = false;
  try {
    Future<dynamic> getJson(String path, Map<String, String> params) async {
      try {
        final r = await httpClient
            .get(Uri.https('lrclib.net', path, params),
                headers: {'User-Agent': _ua})
            .timeout(const Duration(seconds: 12));
        if (r.statusCode == 200 || r.statusCode == 404) {
          sawResponse = true;
          if (r.statusCode == 404) return null;
          return jsonDecode(r.body);
        }
        if (r.statusCode >= 500) networkError = true;
        return null;
      } catch (_) {
        networkError = true;
        return null;
      }
    }

    final identities = lyricsIdentities(t);
    final withArtist =
        identities.where((id) => id.artist.isNotEmpty).toList();
    final durationSec =
        t.durationMs > 0 ? '${(t.durationMs / 1000).round()}' : null;

    // 1) Exact get, loosening album/duration (LRCLIB 404s on mismatch).
    if (withArtist.isNotEmpty) {
      final id = withArtist.first;
      final attempts = <Map<String, String>>[
        {
          'track_name': id.title,
          'artist_name': id.artist,
          if (!isUnknownAlbum(t.album)) 'album_name': cleanDisplay(t.album),
          if (durationSec != null) 'duration': durationSec,
        },
        {
          'track_name': id.title,
          'artist_name': id.artist,
          if (durationSec != null) 'duration': durationSec,
        },
        {'track_name': id.title, 'artist_name': id.artist},
      ];
      final tried = <String>{};
      for (final params in attempts) {
        if (!tried.add(params.toString())) continue;
        final data = await getJson('/api/get', params);
        if (data is Map<String, dynamic>) {
          final res = _fromLrclibJson(data);
          if (res != null &&
              _acceptable(
                  scoreLrclibCandidate(data, t, identities), data, t,
                  identities)) {
            return LyricsFetchOutcome(res);
          }
        }
      }
    }

    // 2) Searches across identity variants; score every candidate.
    final candidates = <String, Map<String, dynamic>>{};
    void collect(dynamic data) {
      if (data is List) {
        for (final e in data) {
          if (e is Map<String, dynamic>) {
            candidates['${e['id'] ?? '${e['trackName']}|${e['artistName']}|${e['duration']}'}'] =
                e;
          }
        }
      }
    }

    LyricsResult? bestSoFar() {
      Map<String, dynamic>? best;
      var bestScore = -1e9;
      for (final c in candidates.values) {
        final s = scoreLrclibCandidate(c, t, identities);
        if (s > bestScore) {
          bestScore = s;
          best = c;
        }
      }
      if (best != null && _acceptable(bestScore, best, t, identities)) {
        return _fromLrclibJson(best);
      }
      return null;
    }

    for (final id in withArtist.take(3)) {
      collect(await getJson('/api/search',
          {'track_name': id.title, 'artist_name': id.artist}));
      final hit = bestSoFar();
      if (hit != null && hit.synced) return LyricsFetchOutcome(hit);
    }
    if (withArtist.isNotEmpty) {
      final id = withArtist.first;
      collect(await getJson(
          '/api/search', {'q': '${id.artist} ${id.title}'}));
      final hit = bestSoFar();
      if (hit != null) return LyricsFetchOutcome(hit);
    }
    // 3) Title-only (unknown artist, or everything above missed).
    final titleOnly = identities.isEmpty ? cleanTitle(t.title) : identities.first.title;
    if (titleOnly.isNotEmpty) {
      collect(await getJson('/api/search', {'q': titleOnly}));
      collect(await getJson('/api/search', {'track_name': titleOnly}));
    }
    final hit = bestSoFar();
    if (hit != null) return LyricsFetchOutcome(hit);
    return LyricsFetchOutcome(null,
        networkError: networkError && !sawResponse);
  } finally {
    if (own) httpClient.close();
  }
}

/// Back-compat wrapper.
Future<LyricsResult?> fetchLrclib(Track t, {http.Client? client}) async =>
    (await fetchLrclibOutcome(t, client: client)).result;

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
    searchLrclib(String query, {http.Client? client}) async {
  final own = client == null;
  final httpClient = client ?? http.Client();
  try {
    final r = await httpClient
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
  } finally {
    if (own) httpClient.close();
  }
}
