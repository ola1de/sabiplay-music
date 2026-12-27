import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:http/http.dart' as http;
import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:just_audio/just_audio.dart';
import 'models.dart';
import 'queue_logic.dart';
import 'services.dart';

/// Playback engine: just_audio for local/downloaded/Audius/Jamendo full audio, wrapped in
/// audio_service for background playback, lock-screen/notification controls,
/// Bluetooth/media-button handling and Android Auto browsing.
/// YouTube tracks never enter this player — they play in the official
/// embedded player screen.
class SabiPlayer extends BaseAudioHandler with ChangeNotifier {
  final AudioPlayer _player = AudioPlayer();
  List<Track> queueTracks = [];
  int index = -1;
  bool shuffle = false;
  SabiRepeatMode repeat = SabiRepeatMode.off;
  Timer? _sleepTimer;
  Timer? _sleepTicker;
  DateTime? sleepEndsAt;
  bool sleepAtTrackEnd = false;
  bool sleepStop = false; // true = stop playback, false = pause
  double _preSleepVolume = 1.0;
  final ValueNotifier<Duration?> sleepRemaining = ValueNotifier(null);

  /// Set by the player screen when a YouTube embed is active so the sleep
  /// timer can pause the embed too.
  Future<void> Function()? onSleepExpire;

  SabiPlayer() {
    _player.playbackEventStream.listen((_) => _broadcast());
    _player.playerStateStream.listen((state) {
      _broadcast();
      _syncWidget();
      notifyListeners();
      if (state.processingState == ProcessingState.completed) {
        if (sleepAtTrackEnd) {
          _expireSleep();
        } else {
          next(auto: true);
        }
      }
    });
    _player.positionStream.listen((_) => _broadcast());
    restoreQueue();
  }

  Future<void> _persistQueue() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('persistent_queue',
          jsonEncode(queueTracks.map((t) => t.toJson()).toList()));
      await prefs.setInt('persistent_queue_index', index);
    } catch (_) {}
  }

  Future<void> restoreQueue() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('persistent_queue');
      if (raw == null || queueTracks.isNotEmpty) return;
      queueTracks = (jsonDecode(raw) as List)
          .map((e) => Track.fromJson((e as Map).cast<String, dynamic>()))
          .where((t) => t.playableUri != null)
          .toList();
      index = (prefs.getInt('persistent_queue_index') ?? 0)
          .clamp(0, queueTracks.isEmpty ? 0 : queueTracks.length - 1);
      _syncQueueSubject();
      notifyListeners();
    } catch (_) {}
  }

  String _lastWidgetKey = '';
  Future<void> _syncWidget() async {
    if (!Platform.isAndroid) return;
    final t = current;
    final key = '${t?.id}|${_player.playing}';
    if (key == _lastWidgetKey) return;
    _lastWidgetKey = key;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('widget_title', t?.title ?? 'SabiPlay Music');
      await prefs.setString(
          'widget_artist', t?.artist ?? 'Tap to play full songs');
      await prefs.setString('widget_artwork', t?.artworkUrl ?? '');
      await prefs.setBool('widget_playing', _player.playing);
      const channel = MethodChannel('ng.olawande.sabiplay/widgets');
      await channel.invokeMethod('updateWidgets');
    } catch (_) {}
  }

  void _syncQueueSubject() {
    queue.add(queueTracks
        .map((t) => MediaItem(
              id: t.id,
              title: t.title,
              artist: t.artist,
              album: t.album.isEmpty ? null : t.album,
              artUri: (t.artworkUrl != null && t.artworkUrl!.startsWith('http'))
                  ? Uri.parse(t.artworkUrl!)
                  : null,
            ))
        .toList());
  }

  Track? get current =>
      (index >= 0 && index < queueTracks.length) ? queueTracks[index] : null;
  bool get playing => _player.playing;
  Stream<Duration> get positionStream => _player.positionStream;
  Stream<Duration?> get durationStream => _player.durationStream;
  Duration get position => _player.position;
  Duration? get duration => _player.duration;
  double get speed => _player.speed;
  double get volume => _player.volume;

  Future<void> playTracks(List<Track> tracks, int startIndex) async {
    final playable = tracks.where((t) => t.playableUri != null).toList();
    if (playable.isEmpty) return;
    final start = tracks[startIndex.clamp(0, tracks.length - 1)];
    queueTracks = playable;
    index = playable.indexWhere((t) => t.id == start.id);
    if (index < 0) index = 0;
    _syncQueueSubject();
    await _persistQueue();
    await _loadCurrent();
  }

  Future<void> playSingle(Track t) => playTracks([t], 0);

  Future<void> _loadCurrent() async {
    final t = current;
    if (t == null || t.playableUri == null) return;
    mediaItem.add(MediaItem(
      id: t.id,
      title: t.title,
      artist: t.artist,
      album: t.album.isEmpty ? null : t.album,
      artUri: (t.artworkUrl != null && t.artworkUrl!.startsWith('http'))
          ? Uri.parse(t.artworkUrl!)
          : null,
      duration: t.durationSec > 0 ? Duration(seconds: t.durationSec) : null,
      extras: {'source': t.source.name},
    ));
    queueTitle.add('SabiPlay Music');
    try {
      await _player.setAudioSource(AudioSource.uri(Uri.parse(t.playableUri!)));
      await _player.setSpeed(store.defaultSpeed);
      await _player.setVolume(store.volume);
      await _player.play();
    } catch (_) {
      // Stream unavailable (offline etc.) — UI stays on the track.
    }
    store.recordPlay(t);
    if (store.dynamicAccent) _updateDynamicAccent(t);
    _broadcast();
    notifyListeners();
  }

  Future<void> _updateDynamicAccent(Track t) async {
    try {
      List<int>? bytes;
      if (t.artworkUrl != null && t.artworkUrl!.startsWith('http')) {
        final res = await http.get(Uri.parse(t.artworkUrl!));
        if (res.statusCode == 200) bytes = res.bodyBytes;
      } else if (t.artworkUrl != null) {
        bytes = await File(t.artworkUrl!).readAsBytes();
      }
      if (bytes == null) return;
      final codec = await ui.instantiateImageCodec(Uint8List.fromList(bytes),
          targetWidth: 16, targetHeight: 16);
      final frame = await codec.getNextFrame();
      final data =
          await frame.image.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (data == null) return;
      var r = 0, g = 0, b = 0, n = 0;
      for (var i = 0; i < data.lengthInBytes; i += 4) {
        final pr = data.getUint8(i),
            pg = data.getUint8(i + 1),
            pb = data.getUint8(i + 2);
        final mx = [pr, pg, pb].reduce((a, b) => a > b ? a : b);
        final mn = [pr, pg, pb].reduce((a, b) => a < b ? a : b);
        if (mx - mn < 40 || mx < 60) continue; // saturated, visible pixels only
        r += pr;
        g += pg;
        b += pb;
        n++;
      }
      if (n == 0) return;
      store.dynamicAccentValue =
          (0xFF << 24) | ((r ~/ n) << 16) | ((g ~/ n) << 8) | (b ~/ n);
      store.refresh();
      notifyListeners();
    } catch (_) {}
  }

  @override
  Future<void> play() async {
    await _player.play();
    notifyListeners();
  }

  @override
  Future<void> pause() async {
    await _player.pause();
    notifyListeners();
  }

  @override
  Future<void> stop() async {
    await _player.stop();
    notifyListeners();
  }

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> skipToNext() => next();

  @override
  Future<void> skipToPrevious() => previous();

  Future<void> dismiss() async {
    await _player.stop();
    queueTracks = [];
    index = -1;
    _syncQueueSubject();
    await _persistQueue();
    notifyListeners();
  }

  Future<void> next({bool auto = false}) async {
    if (queueTracks.isEmpty) return;
    final n = QueueLogic.nextIndex(
        current: index,
        length: queueTracks.length,
        repeat: repeat,
        shuffle: shuffle,
        auto: auto);
    if (n == null) {
      await _player.pause();
      await _player.seek(Duration.zero);
      notifyListeners();
      return;
    }
    if (n == index && auto && repeat == SabiRepeatMode.one) {
      await _player.seek(Duration.zero);
      await _player.play();
      return;
    }
    index = n;
    await _loadCurrent();
  }

  Future<void> previous() async {
    if (_player.position > const Duration(seconds: 3)) {
      await _player.seek(Duration.zero);
      return;
    }
    final p = QueueLogic.previousIndex(
        current: index, length: queueTracks.length, repeat: repeat);
    if (p == null) return;
    index = p;
    await _loadCurrent();
  }

  void toggleShuffle() {
    shuffle = !shuffle;
    notifyListeners();
  }

  void cycleRepeat() {
    repeat = switch (repeat) {
      SabiRepeatMode.off => SabiRepeatMode.all,
      SabiRepeatMode.all => SabiRepeatMode.one,
      SabiRepeatMode.one => SabiRepeatMode.off,
    };
    notifyListeners();
  }

  @override
  Future<void> setSpeed(double speed) async {
    store.defaultSpeed = speed;
    await store.saveSettings();
    await _player.setSpeed(speed);
    notifyListeners();
  }

  Future<void> setVolume(double v) async {
    store.volume = v;
    await store.saveSettings();
    await _player.setVolume(v);
    notifyListeners();
  }

  void addToQueue(Track t) {
    if (t.playableUri == null) return;
    queueTracks.add(t);
    _persistQueue();
    _syncQueueSubject();
    notifyListeners();
  }

  void playNext(Track t) {
    if (t.playableUri == null) return;
    queueTracks.insert(index + 1, t);
    _persistQueue();
    _syncQueueSubject();
    notifyListeners();
  }

  void removeFromQueue(int i) {
    if (i == index) return;
    queueTracks.removeAt(i);
    if (i < index) index--;
    notifyListeners();
  }

  void reorderQueue(int oldIndex, int newIndex) {
    if (newIndex > oldIndex) newIndex--;
    final currentId = current?.id;
    final item = queueTracks.removeAt(oldIndex);
    queueTracks.insert(newIndex, item);
    index = queueTracks.indexWhere((t) => t.id == currentId);
    notifyListeners();
  }

  Future<void> jumpTo(int i) async {
    index = i;
    await _loadCurrent();
  }

  /// Sleep timer: presets/custom duration or end-of-current-track.
  /// Direct audio fades out gently over the final minute; a YouTube embed
  /// (via [onSleepExpire]) pauses at expiry. [stop] stops instead of pausing.
  void setSleepTimer(Duration? d,
      {bool atTrackEnd = false, bool stop = false}) {
    _sleepTimer?.cancel();
    _sleepTicker?.cancel();
    sleepAtTrackEnd = atTrackEnd;
    sleepStop = stop;
    _preSleepVolume = _player.volume;
    if (d == null && !atTrackEnd) {
      sleepEndsAt = null;
      sleepRemaining.value = null;
      _player.setVolume(_preSleepVolume);
      notifyListeners();
      return;
    }
    if (atTrackEnd) {
      sleepEndsAt = null;
      sleepRemaining.value = null;
      notifyListeners();
      return;
    }
    sleepEndsAt = DateTime.now().add(d!);
    _sleepTimer = Timer(d, _expireSleep);
    _sleepTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      final left = sleepEndsAt!.difference(DateTime.now());
      sleepRemaining.value = left.isNegative ? Duration.zero : left;
      // Gentle fade-out over the final 60 seconds (direct audio).
      if (left.inSeconds <= 60 && left.inSeconds >= 0) {
        _player
            .setVolume(_preSleepVolume * (left.inSeconds / 60).clamp(0.0, 1.0));
      }
    });
    sleepRemaining.value = d;
    notifyListeners();
  }

  void extendSleepTimer([Duration extra = const Duration(minutes: 10)]) {
    if (sleepEndsAt == null) return;
    final left = sleepEndsAt!.difference(DateTime.now());
    setSleepTimer(left + extra, stop: sleepStop);
  }

  Future<void> _expireSleep() async {
    _sleepTimer?.cancel();
    _sleepTicker?.cancel();
    sleepEndsAt = null;
    sleepAtTrackEnd = false;
    sleepRemaining.value = null;
    if (onSleepExpire != null) await onSleepExpire!();
    if (sleepStop) {
      await stop();
    } else {
      await pause();
    }
    await _player.setVolume(_preSleepVolume);
    notifyListeners();
  }

  void _broadcast() {
    playbackState.add(PlaybackState(
      controls: [
        MediaControl.skipToPrevious,
        if (_player.playing) MediaControl.pause else MediaControl.play,
        MediaControl.skipToNext,
      ],
      systemActions: const {
        MediaAction.seek,
        MediaAction.seekForward,
        MediaAction.seekBackward,
      },
      androidCompactActionIndices: const [0, 1, 2],
      processingState: switch (_player.processingState) {
        ProcessingState.idle => AudioProcessingState.idle,
        ProcessingState.loading => AudioProcessingState.loading,
        ProcessingState.buffering => AudioProcessingState.buffering,
        ProcessingState.ready => AudioProcessingState.ready,
        ProcessingState.completed => AudioProcessingState.completed,
      },
      playing: _player.playing,
      updatePosition: _player.position,
      bufferedPosition: _player.bufferedPosition,
      speed: _player.speed,
      queueIndex: index >= 0 ? index : null,
    ));
  }

  // Android Auto / media browsing: liked songs + playlists.
  @override
  Future<List<MediaItem>> getChildren(String parentMediaId,
      [Map<String, dynamic>? options]) async {
    if (parentMediaId == AudioService.browsableRootId) {
      return [
        const MediaItem(id: 'liked', title: 'Liked Songs', playable: false),
        const MediaItem(id: 'local', title: 'Offline / Local', playable: false),
        for (final p in store.playlists)
          MediaItem(id: 'pl:${p.id}', title: p.name, playable: false),
      ];
    }
    List<Track> tracks = [];
    if (parentMediaId == 'liked') tracks = store.liked;
    if (parentMediaId == 'local') tracks = store.localTracks;
    if (parentMediaId.startsWith('pl:')) {
      final id = parentMediaId.substring(3);
      final p = store.playlists.where((e) => e.id == id).firstOrNull;
      tracks = p?.tracks ?? [];
    }
    return tracks
        .where((t) => t.playableUri != null)
        .map((t) => MediaItem(
              id: t.id,
              title: t.title,
              artist: t.artist,
              album: t.album,
              playable: true,
              artUri: (t.artworkUrl != null && t.artworkUrl!.startsWith('http'))
                  ? Uri.parse(t.artworkUrl!)
                  : null,
            ))
        .toList();
  }

  @override
  Future<void> playFromMediaId(String mediaId,
      [Map<String, dynamic>? extras]) async {
    final all = <Track>[
      ...store.liked,
      ...store.localTracks,
      for (final p in store.playlists) ...p.tracks,
    ];
    final i = all.indexWhere((t) => t.id == mediaId);
    if (i >= 0) await playTracks(all, i);
  }
}

late SabiPlayer player;

Future<void> initPlayer() async {
  if (!kIsWeb && (Platform.isAndroid || Platform.isIOS || Platform.isMacOS)) {
    player = await AudioService.init(
      builder: () => SabiPlayer(),
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'ng.olawande.sabiplay.audio',
        androidNotificationChannelName: 'SabiPlay Music playback',
        androidNotificationOngoing: true,
        androidStopForegroundOnPause: true,
      ),
    );
  } else {
    // Windows/Linux: audio_service has no implementation; just_audio plays
    // directly and the UI provides keyboard shortcuts + tray controls.
    player = SabiPlayer();
  }
}
