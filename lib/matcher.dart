import 'dart:convert';
import 'models.dart';

/// Migration matching: imported (title, artist) -> best catalog track.
/// Pure scoring (unit-tested); network search lives in services.dart.
class ImportedItem {
  final String title;
  final String artist;
  const ImportedItem(this.title, this.artist);
  @override
  String toString() => '$title — $artist';
}

String normalizeForMatch(String s) {
  var t = s.toLowerCase();
  // Strip common decorations that break matching.
  t = t.replaceAll(
      RegExp(r'\((official|lyric|audio|video|music video|visualizer|hd|4k)[^)]*\)'),
      ' ');
  t = t.replaceAll(RegExp(r'\[[^\]]*\]'), ' ');
  t = t.replaceAll(RegExp(r'\b(feat|ft|featuring)\b.*$'), ' ');
  t = t.replaceAll(RegExp(r'[^a-z0-9 ]'), ' ');
  t = t.replaceAll(RegExp(r'\s+'), ' ').trim();
  return t;
}

double _tokenScore(String a, String b) {
  final ta = normalizeForMatch(a).split(' ').where((e) => e.isNotEmpty).toSet();
  final tb = normalizeForMatch(b).split(' ').where((e) => e.isNotEmpty).toSet();
  if (ta.isEmpty || tb.isEmpty) return 0;
  final inter = ta.intersection(tb).length;
  final jaccard = inter / ta.union(tb).length;
  final containment = inter / (ta.length < tb.length ? ta.length : tb.length);
  return (jaccard * 0.5) + (containment * 0.5);
}

/// 0..1 confidence that [candidate] is the same song as the imported item.
double matchScore(ImportedItem item, Track candidate) {
  final title = _tokenScore(item.title, candidate.title);
  if (item.artist.trim().isEmpty) return title;
  final artist = _tokenScore(item.artist, candidate.artist);
  return (title * 0.7) + (artist * 0.3);
}

class MatchResult {
  final ImportedItem item;
  final Track? track;
  final double score;
  const MatchResult(this.item, this.track, this.score);
  bool get matched => track != null && score >= 0.45;
}

MatchResult bestMatch(ImportedItem item, List<Track> candidates) {
  Track? best;
  var bestScore = 0.0;
  for (final c in candidates) {
    final s = matchScore(item, c);
    if (s > bestScore) {
      bestScore = s;
      best = c;
    }
  }
  return MatchResult(item, bestScore >= 0.45 ? best : null, bestScore);
}

/// Parse imported library text: CSV (title,artist,...), JSON list,
/// Google Takeout watch-history JSON, or Takeout playlist CSV.
List<ImportedItem> parseImportText(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return [];
  if (trimmed.startsWith('[') || trimmed.startsWith('{')) {
    try {
      final data = jsonDecode(trimmed);
      final list = data is List ? data : (data['items'] as List? ?? []);
      final out = <ImportedItem>[];
      for (final e in list) {
        if (e is! Map) continue;
        final m = e.cast<String, dynamic>();
        var title = '${m['title'] ?? m['name'] ?? m['track'] ?? m['song'] ?? ''}';
        var artist = '${m['artist'] ?? m['artistName'] ?? ''}';
        // Google Takeout watch history: title "Watched X", subtitles [{name}]
        if (title.startsWith('Watched ')) title = title.substring(8);
        if (artist.isEmpty && m['subtitles'] is List) {
          final subs = m['subtitles'] as List;
          if (subs.isNotEmpty && subs.first is Map) {
            artist = '${(subs.first as Map)['name'] ?? ''}';
          }
        }
        // "Artist - Title" combined titles
        if (title.contains(' - ')) {
          final parts = title.split(' - ');
          if (artist.isEmpty ||
              normalizeForMatch(parts.first) == normalizeForMatch(artist)) {
            artist = parts.first.trim();
            title = parts.sublist(1).join(' - ').trim();
          }
        }
        if (title.trim().isNotEmpty) out.add(ImportedItem(title.trim(), artist.trim()));
      }
      return out;
    } catch (_) {
      return [];
    }
  }
  // CSV
  final rows = parseCsv(trimmed);
  if (rows.isEmpty) return [];
  var start = 0;
  var titleCol = 0, artistCol = 1;
  final header = rows.first.map((c) => c.toLowerCase().trim()).toList();
  final ti = header.indexWhere((h) => h.contains('title') || h.contains('track') || h.contains('song') || h.contains('name'));
  if (ti >= 0) {
    start = 1;
    titleCol = ti;
    final ai = header.indexWhere((h) => h.contains('artist'));
    if (ai >= 0) artistCol = ai;
  }
  final out = <ImportedItem>[];
  for (var i = start; i < rows.length; i++) {
    final r = rows[i];
    if (r.length <= titleCol) continue;
    var title = r[titleCol].trim();
    var artist = r.length > artistCol ? r[artistCol].trim() : '';
    if (artist.isEmpty && title.contains(' - ')) {
      final parts = title.split(' - ');
      artist = parts.first.trim();
      title = parts.sublist(1).join(' - ').trim();
    }
    if (title.isNotEmpty) out.add(ImportedItem(title, artist));
  }
  return out;
}

/// Minimal RFC-4180-ish CSV parser (quoted fields, embedded commas/newlines).
List<List<String>> parseCsv(String text) {
  final rows = <List<String>>[];
  var row = <String>[];
  var field = StringBuffer();
  var inQuotes = false;
  for (var i = 0; i < text.length; i++) {
    final c = text[i];
    if (inQuotes) {
      if (c == '"') {
        if (i + 1 < text.length && text[i + 1] == '"') {
          field.write('"');
          i++;
        } else {
          inQuotes = false;
        }
      } else {
        field.write(c);
      }
    } else if (c == '"') {
      inQuotes = true;
    } else if (c == ',') {
      row.add(field.toString());
      field = StringBuffer();
    } else if (c == '\n' || c == '\r') {
      if (c == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
      row.add(field.toString());
      field = StringBuffer();
      if (row.any((e) => e.trim().isNotEmpty)) rows.add(row);
      row = <String>[];
    } else {
      field.write(c);
    }
  }
  row.add(field.toString());
  if (row.any((e) => e.trim().isNotEmpty)) rows.add(row);
  return rows;
}
