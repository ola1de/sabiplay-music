import 'dart:convert';
import 'dart:typed_data';

/// Pure-Dart audio tag read/write. Write support: MP3 (ID3v2.3),
/// FLAC (Vorbis comment + picture). Read-only: M4A/MP4 atoms, OGG Vorbis.
/// Writes preserve unknown frames/blocks and never touch audio payload.
class TagData {
  String title = '', artist = '', album = '', albumArtist = '';
  String genre = '', composer = '', lyrics = '';
  int year = 0, trackNo = 0, discNo = 0;
  Uint8List? artwork;
  String artworkMime = 'image/jpeg';
  bool get isEmpty =>
      title.isEmpty && artist.isEmpty && album.isEmpty && artwork == null;
}

String detectFormat(Uint8List b, String name) {
  final n = name.toLowerCase();
  if (b.length > 4 && b[0] == 0x66 && b[1] == 0x4C && b[2] == 0x61 && b[3] == 0x43) return 'flac';
  if (b.length > 8 && String.fromCharCodes(b.sublist(4, 8)) == 'ftyp') return 'm4a';
  if (b.length > 4 && String.fromCharCodes(b.sublist(0, 4)) == 'OggS') return 'ogg';
  if (b.length > 3 && String.fromCharCodes(b.sublist(0, 3)) == 'ID3') return 'mp3';
  if (n.endsWith('.flac')) return 'flac';
  if (n.endsWith('.m4a') || n.endsWith('.mp4') || n.endsWith('.aac')) return 'm4a';
  if (n.endsWith('.ogg') || n.endsWith('.opus')) return 'ogg';
  return 'mp3';
}

bool canWriteTags(String format) => format == 'mp3' || format == 'flac';

TagData readTags(Uint8List b, String name) {
  try {
    switch (detectFormat(b, name)) {
      case 'flac':
        return _readFlac(b);
      case 'm4a':
        return _readM4a(b);
      case 'ogg':
        return _readOgg(b);
      default:
        return _readId3(b);
    }
  } catch (_) {
    return TagData();
  }
}

/// Returns new file bytes with [t] written. Throws on unsupported/corrupt.
Uint8List writeTags(Uint8List b, String name, TagData t) {
  final f = detectFormat(b, name);
  if (f == 'mp3') return _writeId3(b, t);
  if (f == 'flac') return _writeFlac(b, t);
  throw UnsupportedError(
      'Tag writing is not supported for ${f.toUpperCase()} files yet. Your file was not changed.');
}

// ---------------- ID3v2 ----------------
int _syncSafe(Uint8List b, int o) =>
    ((b[o] & 0x7f) << 21) | ((b[o + 1] & 0x7f) << 14) | ((b[o + 2] & 0x7f) << 7) | (b[o + 3] & 0x7f);

class _Frame {
  final String id;
  final Uint8List data;
  _Frame(this.id, this.data);
}

({List<_Frame> frames, int audioStart, int version}) _parseId3(Uint8List b) {
  if (b.length < 10 || String.fromCharCodes(b.sublist(0, 3)) != 'ID3') {
    return (frames: <_Frame>[], audioStart: 0, version: 3);
  }
  final version = b[3];
  final size = _syncSafe(b, 6);
  var pos = 10;
  final end = (10 + size).clamp(0, b.length);
  final frames = <_Frame>[];
  while (pos + 10 <= end) {
    final id = String.fromCharCodes(b.sublist(pos, pos + 4));
    if (!RegExp(r'^[A-Z0-9]{4}$').hasMatch(id)) break;
    final len = version == 4
        ? _syncSafe(b, pos + 4)
        : (b[pos + 4] << 24) | (b[pos + 5] << 16) | (b[pos + 6] << 8) | b[pos + 7];
    if (len < 0 || pos + 10 + len > b.length) break;
    frames.add(_Frame(id, Uint8List.fromList(b.sublist(pos + 10, pos + 10 + len))));
    pos += 10 + len;
  }
  return (frames: frames, audioStart: end, version: version);
}

String _decodeText(Uint8List d) {
  if (d.isEmpty) return '';
  final enc = d[0];
  final body = d.sublist(1);
  try {
    switch (enc) {
      case 0:
        return latin1.decode(body).replaceAll('\x00', '').trim();
      case 1:
        // UTF-16 with BOM
        if (body.length >= 2 && body[0] == 0xFF && body[1] == 0xFE) {
          return _utf16(body.sublist(2), true);
        }
        if (body.length >= 2 && body[0] == 0xFE && body[1] == 0xFF) {
          return _utf16(body.sublist(2), false);
        }
        return _utf16(body, false);
      case 2:
        return _utf16(body, false);
      default:
        return utf8.decode(body, allowMalformed: true).replaceAll('\x00', '').trim();
    }
  } catch (_) {
    return '';
  }
}

String _utf16(Uint8List b, bool le) {
  final units = <int>[];
  for (var i = 0; i + 1 < b.length; i += 2) {
    units.add(le ? b[i] | (b[i + 1] << 8) : (b[i] << 8) | b[i + 1]);
  }
  return String.fromCharCodes(units).replaceAll('\x00', '').trim();
}

Uint8List _encodeText(String s) =>
    Uint8List.fromList([3, ...utf8.encode(s)]); // UTF-8 (v2.4 style, widely read)

TagData _readId3(Uint8List b) {
  final t = TagData();
  final p = _parseId3(b);
  for (final f in p.frames) {
    switch (f.id) {
      case 'TIT2': t.title = _decodeText(f.data); break;
      case 'TPE1': t.artist = _decodeText(f.data); break;
      case 'TALB': t.album = _decodeText(f.data); break;
      case 'TPE2': t.albumArtist = _decodeText(f.data); break;
      case 'TCON': t.genre = _decodeText(f.data); break;
      case 'TCOM': t.composer = _decodeText(f.data); break;
      case 'TYER': case 'TDRC':
        t.year = int.tryParse(_decodeText(f.data).substring(0, 4.clamp(0, _decodeText(f.data).length))) ?? 0; break;
      case 'TRCK': t.trackNo = int.tryParse(_decodeText(f.data).split('/').first) ?? 0; break;
      case 'TPOS': t.discNo = int.tryParse(_decodeText(f.data).split('/').first) ?? 0; break;
      case 'USLT':
        if (f.data.length > 4) {
          final rest = f.data.sublist(4);
          final zero = f.data[0] == 1 || f.data[0] == 2 ? _findDoubleZero(rest) : rest.indexOf(0);
          if (zero >= 0) {
            final step = (f.data[0] == 1 || f.data[0] == 2) ? 2 : 1;
            t.lyrics = _decodeText(Uint8List.fromList([f.data[0], ...rest.sublist(zero + step)]));
          }
        }
        break;
      case 'APIC':
        try {
          var i = 1;
          while (i < f.data.length && f.data[i] != 0) { i++; }
          t.artworkMime = latin1.decode(f.data.sublist(1, i));
          i++; // mime zero
          i++; // picture type
          if (f.data[0] == 1 || f.data[0] == 2) {
            while (i + 1 < f.data.length && !(f.data[i] == 0 && f.data[i + 1] == 0)) { i += 2; }
            i += 2;
          } else {
            while (i < f.data.length && f.data[i] != 0) { i++; }
            i++;
          }
          if (i < f.data.length) t.artwork = Uint8List.fromList(f.data.sublist(i));
        } catch (_) {}
        break;
    }
  }
  return t;
}

int _findDoubleZero(Uint8List b) {
  for (var i = 0; i + 1 < b.length; i += 2) {
    if (b[i] == 0 && b[i + 1] == 0) return i;
  }
  return -1;
}

Uint8List _writeId3(Uint8List b, TagData t) {
  final p = _parseId3(b);
  const managed = {'TIT2','TPE1','TALB','TPE2','TCON','TCOM','TYER','TDRC','TRCK','TPOS','USLT','APIC'};
  final frames = p.frames.where((f) => !managed.contains(f.id)).toList();
  void add(String id, String v) {
    if (v.trim().isNotEmpty) frames.add(_Frame(id, _encodeText(v.trim())));
  }
  add('TIT2', t.title); add('TPE1', t.artist); add('TALB', t.album);
  add('TPE2', t.albumArtist); add('TCON', t.genre); add('TCOM', t.composer);
  if (t.year > 0) add('TDRC', '${t.year}');
  if (t.trackNo > 0) add('TRCK', '${t.trackNo}');
  if (t.discNo > 0) add('TPOS', '${t.discNo}');
  if (t.lyrics.trim().isNotEmpty) {
    frames.add(_Frame('USLT', Uint8List.fromList(
        [3, ...latin1.encode('eng'), 0, ...utf8.encode(t.lyrics)])));
  }
  if (t.artwork != null && t.artwork!.isNotEmpty) {
    frames.add(_Frame('APIC', Uint8List.fromList([
      3, ...latin1.encode(t.artworkMime), 0, 3, 0, ...t.artwork!
    ])));
  }
  final body = BytesBuilder();
  for (final f in frames) {
    body.add(latin1.encode(f.id));
    final len = f.data.length;
    body.add([(len >> 21) & 0x7f, (len >> 14) & 0x7f, (len >> 7) & 0x7f, len & 0x7f]);
    body.add([0, 0]);
    body.add(f.data);
  }
  final bodyBytes = body.toBytes();
  final size = bodyBytes.length;
  final header = Uint8List.fromList([
    ...latin1.encode('ID3'), 4, 0, 0,
    (size >> 21) & 0x7f, (size >> 14) & 0x7f, (size >> 7) & 0x7f, size & 0x7f
  ]);
  final out = BytesBuilder()
    ..add(header)
    ..add(bodyBytes)
    ..add(b.sublist(p.audioStart));
  final result = out.toBytes();
  // Verify round-trip before caller replaces the file.
  final check = _readId3(result);
  if (t.title.isNotEmpty && check.title != t.title.trim()) {
    throw StateError('Tag verification failed; file not changed.');
  }
  return result;
}

// ---------------- FLAC ----------------
class _Block { final int type; final Uint8List data; _Block(this.type, this.data); }

({List<_Block> blocks, int audioStart}) _parseFlac(Uint8List b) {
  if (b.length < 8 || String.fromCharCodes(b.sublist(0, 4)) != 'fLaC') {
    throw const FormatException('Not a FLAC file');
  }
  final blocks = <_Block>[];
  var pos = 4;
  while (pos + 4 <= b.length) {
    final last = (b[pos] & 0x80) != 0;
    final type = b[pos] & 0x7f;
    final len = (b[pos + 1] << 16) | (b[pos + 2] << 8) | b[pos + 3];
    if (pos + 4 + len > b.length) throw const FormatException('Corrupt FLAC metadata');
    blocks.add(_Block(type, Uint8List.fromList(b.sublist(pos + 4, pos + 4 + len))));
    pos += 4 + len;
    if (last) break;
  }
  return (blocks: blocks, audioStart: pos);
}

Map<String, String> _vorbisParse(Uint8List d) {
  final out = <String, String>{};
  var pos = 0;
  int u32() { final v = d[pos] | (d[pos+1] << 8) | (d[pos+2] << 16) | (d[pos+3] << 24); pos += 4; return v; }
  if (d.length < 8) return out;
  final vendorLen = u32();
  pos += vendorLen;
  if (pos + 4 > d.length) return out;
  final count = u32();
  for (var i = 0; i < count && pos + 4 <= d.length; i++) {
    final len = u32();
    if (pos + len > d.length) break;
    final s = utf8.decode(d.sublist(pos, pos + len), allowMalformed: true);
    pos += len;
    final eq = s.indexOf('=');
    if (eq > 0) out[s.substring(0, eq).toUpperCase()] = s.substring(eq + 1);
  }
  return out;
}

Uint8List _vorbisBuild(Map<String, String> fields) {
  final bb = BytesBuilder();
  void u32(int v) => bb.add([v & 0xff, (v >> 8) & 0xff, (v >> 16) & 0xff, (v >> 24) & 0xff]);
  final vendor = utf8.encode('SabiPlay Music');
  u32(vendor.length); bb.add(vendor);
  final entries = fields.entries.where((e) => e.value.trim().isNotEmpty).toList();
  u32(entries.length);
  for (final e in entries) {
    final s = utf8.encode('${e.key}=${e.value.trim()}');
    u32(s.length); bb.add(s);
  }
  return bb.toBytes();
}

TagData _readFlac(Uint8List b) {
  final t = TagData();
  final p = _parseFlac(b);
  for (final bl in p.blocks) {
    if (bl.type == 4) {
      final m = _vorbisParse(bl.data);
      t.title = m['TITLE'] ?? ''; t.artist = m['ARTIST'] ?? '';
      t.album = m['ALBUM'] ?? ''; t.albumArtist = m['ALBUMARTIST'] ?? '';
      t.genre = m['GENRE'] ?? ''; t.composer = m['COMPOSER'] ?? '';
      t.lyrics = m['LYRICS'] ?? '';
      t.year = int.tryParse((m['DATE'] ?? '0').substring(0, 4.clamp(0, (m['DATE'] ?? '').length))) ?? 0;
      t.trackNo = int.tryParse((m['TRACKNUMBER'] ?? '0').split('/').first) ?? 0;
      t.discNo = int.tryParse((m['DISCNUMBER'] ?? '0').split('/').first) ?? 0;
    } else if (bl.type == 6) {
      try {
        var pos = 4;
        int u32be() { final v = (bl.data[pos] << 24) | (bl.data[pos+1] << 16) | (bl.data[pos+2] << 8) | bl.data[pos+3]; pos += 4; return v; }
        final mimeLen = u32be();
        t.artworkMime = latin1.decode(bl.data.sublist(pos, pos + mimeLen)); pos += mimeLen;
        final descLen = u32be(); pos += descLen;
        pos += 16;
        final dataLen = u32be();
        t.artwork = Uint8List.fromList(bl.data.sublist(pos, pos + dataLen));
      } catch (_) {}
    }
  }
  return t;
}

Uint8List _writeFlac(Uint8List b, TagData t) {
  final p = _parseFlac(b);
  final blocks = p.blocks.where((x) => x.type != 4 && x.type != 6 && x.type != 1).toList();
  // Keep STREAMINFO first.
  blocks.sort((a, b2) => a.type == 0 ? -1 : (b2.type == 0 ? 1 : 0));
  final comment = _Block(4, _vorbisBuild({
    'TITLE': t.title, 'ARTIST': t.artist, 'ALBUM': t.album,
    'ALBUMARTIST': t.albumArtist, 'GENRE': t.genre, 'COMPOSER': t.composer,
    'LYRICS': t.lyrics,
    'DATE': t.year > 0 ? '${t.year}' : '',
    'TRACKNUMBER': t.trackNo > 0 ? '${t.trackNo}' : '',
    'DISCNUMBER': t.discNo > 0 ? '${t.discNo}' : '',
  }));
  blocks.add(comment);
  if (t.artwork != null && t.artwork!.isNotEmpty) {
    final bb = BytesBuilder();
    void u32be(int v) => bb.add([(v >> 24) & 0xff, (v >> 16) & 0xff, (v >> 8) & 0xff, v & 0xff]);
    u32be(3);
    final mime = latin1.encode(t.artworkMime);
    u32be(mime.length); bb.add(mime);
    u32be(0); // description
    u32be(0); u32be(0); u32be(0); u32be(0); // w,h,depth,colors
    u32be(t.artwork!.length); bb.add(t.artwork!);
    blocks.add(_Block(6, bb.toBytes()));
  }
  final out = BytesBuilder()..add(latin1.encode('fLaC'));
  for (var i = 0; i < blocks.length; i++) {
    final bl = blocks[i];
    final last = i == blocks.length - 1;
    out.add([(last ? 0x80 : 0) | bl.type,
      (bl.data.length >> 16) & 0xff, (bl.data.length >> 8) & 0xff, bl.data.length & 0xff]);
    out.add(bl.data);
  }
  out.add(b.sublist(p.audioStart));
  final result = out.toBytes();
  final check = _readFlac(result);
  if (t.title.isNotEmpty && check.title != t.title.trim()) {
    throw StateError('Tag verification failed; file not changed.');
  }
  return result;
}

// ---------------- M4A read ----------------
TagData _readM4a(Uint8List b) {
  final t = TagData();
  void walk(int start, int end) {
    var pos = start;
    while (pos + 8 <= end && pos + 8 <= b.length) {
      var size = (b[pos] << 24) | (b[pos+1] << 16) | (b[pos+2] << 8) | b[pos+3];
      final type = String.fromCharCodes(b.sublist(pos + 4, pos + 8));
      if (size == 1) { size = 0; for (var i = 0; i < 8; i++) { size = (size << 8) | b[pos + 8 + i]; } }
      if (size < 8) break;
      final atomEnd = (pos + size).clamp(0, b.length);
      if (['moov', 'udta', 'trak', 'mdia'].contains(type)) {
        walk(pos + 8, atomEnd);
      } else if (type == 'meta') {
        walk(pos + 12, atomEnd);
      } else if (type == 'ilst') {
        var p2 = pos + 8;
        while (p2 + 8 <= atomEnd) {
          final s2 = (b[p2] << 24) | (b[p2+1] << 16) | (b[p2+2] << 8) | b[p2+3];
          if (s2 < 8) break;
          final key = String.fromCharCodes(b.sublist(p2 + 4, p2 + 8));
          // find 'data' child
          var p3 = p2 + 8;
          while (p3 + 16 <= p2 + s2 && p3 + 8 <= b.length) {
            final s3 = (b[p3] << 24) | (b[p3+1] << 16) | (b[p3+2] << 8) | b[p3+3];
            final ty3 = String.fromCharCodes(b.sublist(p3 + 4, p3 + 8));
            if (s3 < 8) break;
            if (ty3 == 'data' && p3 + 16 <= b.length) {
              final payload = b.sublist(p3 + 16, (p3 + s3).clamp(0, b.length));
              final text = utf8.decode(payload, allowMalformed: true).trim();
              switch (key) {
                case '©nam': t.title = text; break;
                case '©ART': case 'aART': if (key == '©ART') { t.artist = text; } else { t.albumArtist = text; } break;
                case '©alb': t.album = text; break;
                case '©gen': t.genre = text; break;
                case '©wrt': t.composer = text; break;
                case '©lyr': t.lyrics = text; break;
                case '©day': t.year = int.tryParse(text.substring(0, 4.clamp(0, text.length))) ?? 0; break;
                case 'trkn': if (payload.length >= 4) t.trackNo = (payload[2] << 8) | payload[3]; break;
                case 'disk': if (payload.length >= 4) t.discNo = (payload[2] << 8) | payload[3]; break;
                case 'covr': t.artwork = Uint8List.fromList(payload); break;
              }
            }
            p3 += s3;
          }
          p2 += s2;
        }
      }
      pos += size;
    }
  }
  walk(0, b.length);
  return t;
}

// ---------------- OGG read ----------------
TagData _readOgg(Uint8List b) {
  final t = TagData();
  // Concatenate packet data from first pages until comment header found.
  final packets = BytesBuilder();
  var pos = 0;
  var pages = 0;
  while (pos + 27 <= b.length && pages < 10) {
    if (String.fromCharCodes(b.sublist(pos, pos + 4)) != 'OggS') break;
    final segCount = b[pos + 26];
    if (pos + 27 + segCount > b.length) break;
    var dataLen = 0;
    for (var i = 0; i < segCount; i++) { dataLen += b[pos + 27 + i]; }
    final start = pos + 27 + segCount;
    packets.add(b.sublist(start, (start + dataLen).clamp(0, b.length)));
    pos = start + dataLen;
    pages++;
    final soFar = packets.toBytes();
    final idx = _indexOf(soFar, latin1.encode('\x03vorbis'));
    final idxOpus = _indexOf(soFar, latin1.encode('OpusTags'));
    final at = idx >= 0 ? idx + 7 : (idxOpus >= 0 ? idxOpus + 8 : -1);
    if (at >= 0 && soFar.length > at + 8) {
      final m = _vorbisParse(Uint8List.fromList(soFar.sublist(at)));
      t.title = m['TITLE'] ?? ''; t.artist = m['ARTIST'] ?? '';
      t.album = m['ALBUM'] ?? ''; t.albumArtist = m['ALBUMARTIST'] ?? '';
      t.genre = m['GENRE'] ?? ''; t.composer = m['COMPOSER'] ?? '';
      t.lyrics = m['LYRICS'] ?? '';
      t.year = int.tryParse((m['DATE'] ?? '0').substring(0, 4.clamp(0, (m['DATE'] ?? '').length))) ?? 0;
      t.trackNo = int.tryParse((m['TRACKNUMBER'] ?? '0').split('/').first) ?? 0;
      break;
    }
  }
  return t;
}

int _indexOf(Uint8List hay, List<int> needle) {
  outer:
  for (var i = 0; i + needle.length <= hay.length; i++) {
    for (var j = 0; j < needle.length; j++) {
      if (hay[i + j] != needle[j]) continue outer;
    }
    return i;
  }
  return -1;
}
