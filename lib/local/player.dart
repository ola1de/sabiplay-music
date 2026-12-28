import 'dart:async';
import 'dart:io';
import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'models.dart';
import 'store.dart';

class SabiAudioHandler extends BaseAudioHandler with QueueHandler, SeekHandler {
  final AudioPlayer player = AudioPlayer();
  SabiAudioHandler() {
    player.playbackEventStream.listen((event) {
      playbackState.add(playbackState.value.copyWith(
        controls: [
          MediaControl.skipToPrevious,
          if (player.playing) MediaControl.pause else MediaControl.play,
          MediaControl.skipToNext,
        ],
        systemActions: const {
          MediaAction.seek, MediaAction.seekForward, MediaAction.seekBackward
        },
        androidCompactActionIndices: const [0, 1, 2],
        processingState: const {
          ProcessingState.idle: AudioProcessingState.idle,
          ProcessingState.loading: AudioProcessingState.loading,
          ProcessingState.buffering: AudioProcessingState.buffering,
          ProcessingState.ready: AudioProcessingState.ready,
          ProcessingState.completed: AudioProcessingState.completed,
        }[player.processingState]!,
        playing: player.playing,
        updatePosition: player.position,
        bufferedPosition: player.bufferedPosition,
        speed: player.speed,
        queueIndex: event.currentIndex,
      ));
    });
  }
  @override
  Future<void> play() => player.play();
  @override
  Future<void> pause() => player.pause();
  @override
  Future<void> seek(Duration position) => player.seek(position);
  @override
  Future<void> skipToNext() => player.seekToNext();
  @override
  Future<void> skipToPrevious() => player.seekToPrevious();
  @override
  Future<void> stop() async {
    await player.stop();
    await super.stop();
  }
}

class PlayerController extends ChangeNotifier {
  final AppStore store;
  SabiAudioHandler? _handler;
  SabiAudioHandler get handler => _handler!;
  AudioPlayer get player => handler.player;
  bool get handlerReady => _handler != null;

  /// Safe before init / in widget tests.
  Stream<Duration> get positionStream =>
      handlerReady ? player.positionStream : Stream.value(Duration.zero);
  Duration get position => handlerReady ? player.position : Duration.zero;
  Duration? get duration => handlerReady ? player.duration : null;
  Track? get nextTrack =>
      index + 1 >= 0 && index + 1 < queue.length ? queue[index + 1] : null;
  List<Track> queue = [];
  int index = -1;
  bool shuffle = false;
  LoopMode loop = LoopMode.off;
  Timer? _sleepTimer;
  DateTime? sleepEnds;
  bool sleepEndOfTrack = false;
  String? error;
  VoidCallback? onPlayStarted;

  // stats tracking
  DateTime? _startedAt;
  int _listenedSec = 0;
  Timer? _tick;
  Track? _statsTrack;

  PlayerController(this.store);

  Track? get current =>
      index >= 0 && index < queue.length ? queue[index] : null;
  bool get playing => handlerReady && player.playing;

  Future<void> init() async {
    _handler = await AudioService.init(
      builder: () => SabiAudioHandler(),
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'ng.olawande.sabiplay.playback',
        androidNotificationChannelName: 'SabiPlay playback',
        androidNotificationOngoing: true,
        androidStopForegroundOnPause: true,
      ),
    );
    player.currentIndexStream.listen((i) {
      if (i != null && i != index) {
        _finishStats(completed: false);
        index = i;
        _beginStats();
        store.ensureLyricsForPlayback(current, nextTrack);
        notifyListeners();
      }
    });
    player.playerStateStream.listen((s) {
      if (s.processingState == ProcessingState.completed) {
        _finishStats(completed: true);
        if (sleepEndOfTrack) {
          sleepEndOfTrack = false;
          player.pause();
        }
      }
      notifyListeners();
    });
    player.positionStream.listen((_) => notifyListeners());
    await player.setSpeed(store.speed);
  }

  AudioSource _source(Track t) {
    final uri = t.uri != null
        ? Uri.parse(t.uri!)
        : Uri.file(t.path ?? t.id);
    return AudioSource.uri(uri,
        tag: MediaItem(
          id: t.id,
          title: t.title,
          artist: t.artist,
          album: t.album,
          genre: t.genre,
          duration: t.durationMs > 0 ? t.duration : null,
        ));
  }

  Future<void> playQueue(List<Track> tracks, int start) async {
    if (tracks.isEmpty) return;
    _finishStats(completed: false);
    queue = List.of(tracks);
    index = start;
    error = null;
    try {
      await player.setAudioSources(queue.map(_source).toList(),
          initialIndex: start);
      await player.setShuffleModeEnabled(shuffle);
      await player.setLoopMode(loop);
      handler.queue.add(queue
          .map((t) => MediaItem(
              id: t.id, title: t.title, artist: t.artist, album: t.album,
              duration: t.durationMs > 0 ? t.duration : null))
          .toList());
      _syncMediaItem();
      onPlayStarted?.call();
      await player.play();
      _beginStats();
      store.ensureLyricsForPlayback(current, nextTrack);
      if (current != null) store.recordHistory(current!.id);
    } catch (e) {
      error = 'Could not play this file. It may be corrupt or unsupported.';
    }
    notifyListeners();
  }

  void _syncMediaItem() {
    final t = current;
    if (t == null) return;
    handler.mediaItem.add(MediaItem(
        id: t.id, title: t.title, artist: t.artist, album: t.album,
        genre: t.genre,
        duration: t.durationMs > 0 ? t.duration : null));
  }

  void _beginStats() {
    _statsTrack = current;
    _startedAt = DateTime.now();
    _listenedSec = 0;
    _tick?.cancel();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (player.playing) _listenedSec++;
    });
    _syncMediaItem();
    if (current != null) store.recordHistory(current!.id);
  }

  void _finishStats({required bool completed}) {
    _tick?.cancel();
    final t = _statsTrack;
    if (t != null && _startedAt != null && _listenedSec >= 3) {
      final skipped = !completed &&
          t.durationMs > 0 &&
          _listenedSec < t.durationMs / 1000 * 0.5;
      store.recordEvent(PlayEvent(t.id, t.title, t.artist, t.album, t.genre,
          _startedAt!.millisecondsSinceEpoch, _listenedSec, completed, skipped));
    }
    _statsTrack = null;
    _startedAt = null;
    _listenedSec = 0;
  }

  /// True shuffle: whole queue shuffled by the player, random start,
  /// every song plays once before repeating (no subset repeats).
  Future<void> playShuffled(List<Track> tracks) async {
    if (tracks.isEmpty) return;
    shuffle = true;
    final start = DateTime.now().microsecondsSinceEpoch % tracks.length;
    await playQueue(tracks, start);
    await player.setShuffleModeEnabled(true);
    await player.shuffle();
    notifyListeners();
  }

  Future<void> toggle() async {
    if (player.playing) {
      await player.pause();
    } else {
      await player.play();
    }
    notifyListeners();
  }

  Future<void> next() => player.seekToNext();
  Future<void> previous() async {
    if (position.inSeconds > 4) {
      await player.seek(Duration.zero);
    } else {
      await player.seekToPrevious();
    }
  }

  Future<void> seek(Duration d) => player.seek(d);

  Future<void> setShuffle(bool v) async {
    shuffle = v;
    await player.setShuffleModeEnabled(v);
    if (v) await player.shuffle();
    notifyListeners();
  }

  Future<void> cycleLoop() async {
    loop = switch (loop) {
      LoopMode.off => LoopMode.all,
      LoopMode.all => LoopMode.one,
      LoopMode.one => LoopMode.off,
    };
    await player.setLoopMode(loop);
    notifyListeners();
  }

  Future<void> setSpeed(double v) async {
    store.speed = v;
    store.saveSettings();
    await player.setSpeed(v);
    notifyListeners();
  }

  void removeFromQueue(int i) {
    if (i < 0 || i >= queue.length) return;
    queue.removeAt(i);
    player.removeAudioSourceAt(i);
    if (i < index) index--;
    notifyListeners();
  }

  void insertNext(Track t) {
    final at = index + 1;
    queue.insert(at, t);
    player.insertAudioSource(at, _source(t));
    notifyListeners();
  }

  void addToQueue(Track t) {
    queue.add(t);
    player.addAudioSource(_source(t));
    notifyListeners();
  }

  void reorderQueue(int oldI, int newI) {
    if (newI > oldI) newI--;
    final t = queue.removeAt(oldI);
    queue.insert(newI, t);
    player.moveAudioSource(oldI, newI);
    notifyListeners();
  }

  void setSleepTimer(Duration? d, {bool endOfTrack = false}) {
    _sleepTimer?.cancel();
    sleepEndOfTrack = endOfTrack;
    if (d == null) {
      sleepEnds = null;
    } else {
      sleepEnds = DateTime.now().add(d);
      _sleepTimer = Timer(d, () async {
        // gentle fade
        for (var v = 1.0; v > 0; v -= 0.1) {
          await player.setVolume(v);
          await Future<void>.delayed(const Duration(milliseconds: 300));
        }
        await player.pause();
        await player.setVolume(1);
        sleepEnds = null;
        notifyListeners();
      });
    }
    notifyListeners();
  }

  bool get isDesktop => Platform.isWindows || Platform.isMacOS || Platform.isLinux;
}
