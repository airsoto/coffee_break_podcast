import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';

import 'app_state.dart';
import 'models.dart';

class PlaybackSection {
  const PlaybackSection({
    required this.episode,
    required this.title,
    required this.startSeconds,
    required this.endSeconds,
    this.isTopic = true,
  });

  final Episode episode;
  final String title;
  final int startSeconds;
  final int endSeconds;
  final bool isTopic;

  int get durationSeconds => max(0, endSeconds - startSeconds);
}

class AudioController extends ChangeNotifier {
  AudioController(this.state) {
    _positionSub = player.positionStream.listen((value) {
      position = value;
      final current = section;
      final playingEpisode = episode;
      if (playingEpisode != null) {
        final absoluteSeconds = (current?.startSeconds ?? 0) + value.inSeconds;
        if (value.inSeconds % 5 == 0) {
          state.setProgress(playingEpisode.id, absoluteSeconds);
        }
        // Only mark the entire episode as completed near its actual end.
        final lastSection = current == null ||
            current.endSeconds >= playingEpisode.durationSeconds;
        if (playingEpisode.durationSeconds > 0 &&
            lastSection &&
            absoluteSeconds >= playingEpisode.durationSeconds * .98) {
          state.markCompleted(playingEpisode.id);
        }
      }
      notifyListeners();
    });
    _durationSub = player.durationStream.listen((value) {
      duration = value ?? Duration.zero;
      notifyListeners();
    });
    _playerSub = player.playerStateStream.listen((_) => notifyListeners());
    _indexSub = player.currentIndexStream.listen(_onIndexChanged);
  }

  final AppState state;
  final AudioPlayer player = AudioPlayer();
  Episode? episode;
  PlaybackSection? section;
  Duration position = Duration.zero;
  Duration duration = Duration.zero;
  DateTime? sleepEndsAt;
  bool randomMode = false;

  List<PlaybackSection> _queue = const [];
  Timer? _sleepTimer;
  late final StreamSubscription<Duration> _positionSub;
  late final StreamSubscription<Duration?> _durationSub;
  late final StreamSubscription<PlayerState> _playerSub;
  late final StreamSubscription<int?> _indexSub;

  bool get playing => player.playing;
  bool get hasNext => player.hasNext;
  bool get hasPrevious => player.hasPrevious;
  String get displayTitle => episode?.title ?? '';
  String get displaySubtitle {
    final item = section;
    if (item == null) return episode == null ? '' : 'Ep. ${episode!.number}${episode!.part}';
    return item.isTopic
        ? 'Tema: ${item.title} · Ep. ${item.episode.number}${item.episode.part}'
        : 'Ep. ${item.episode.number}${item.episode.part}';
  }

  Duration? get sleepRemaining {
    final end = sleepEndsAt;
    if (end == null) return null;
    final remaining = end.difference(DateTime.now());
    return remaining.isNegative ? Duration.zero : remaining;
  }

  Future<void> play(Episode value, {int? atSeconds}) async {
    if (value.audioUrl.isEmpty) return;
    randomMode = false;
    _queue = const [];
    section = null;
    episode = value;
    final resumeAt = atSeconds ?? state.progress[value.id] ?? 0;
    await player.setAudioSource(
      AudioSource.uri(
        Uri.parse(value.audioUrl),
        tag: _mediaItem(
          value,
          value.title,
          idSuffix: 'episode',
          duration: value.durationSeconds > 0 ? Duration(seconds: value.durationSeconds) : null,
        ),
      ),
      initialPosition: Duration(seconds: resumeAt),
    );
    state.recordPlayed(value.id);
    await player.play();
    notifyListeners();
  }

  Future<void> playTopic(Episode value, Topic topic) async {
    final sections = _sectionsForEpisode(value);
    final initialIndex = sections.indexWhere(
      (item) => item.startSeconds == topic.seconds && item.title == topic.title,
    );
    if (initialIndex < 0) {
      await play(value, atSeconds: topic.seconds);
      return;
    }
    await _playSections(sections, initialIndex: initialIndex, random: false);
  }

  Future<int> playRandomTopics({int maximum = 100}) async {
    final sections = <PlaybackSection>[
      for (final item in state.episodes) ..._sectionsForEpisode(item),
    ]..shuffle(Random());
    if (sections.isEmpty) return 0;
    final selection = sections.take(maximum).toList(growable: false);
    await _playSections(selection, random: true);
    return selection.length;
  }

  Future<void> playPlaylist(Playlist playlist, PlaylistItem selected) async {
    final items = <PlaybackSection>[];
    var selectedIndex = 0;
    for (final saved in playlist.items) {
      final value = state.byId(saved.episodeId);
      if (value == null || value.audioUrl.isEmpty) continue;
      PlaybackSection? playback;
      if (saved.seconds > 0 || saved.label.isNotEmpty) {
        final matches = _sectionsForEpisode(value);
        for (final candidate in matches) {
          if (candidate.startSeconds == saved.seconds) {
            playback = candidate;
            break;
          }
        }
      }
      playback ??= PlaybackSection(
        episode: value,
        title: saved.label.isEmpty ? value.title : saved.label,
        startSeconds: saved.seconds,
        endSeconds: value.durationSeconds,
        isTopic: saved.seconds > 0 || saved.label.isNotEmpty,
      );
      if (saved.episodeId == selected.episodeId &&
          saved.seconds == selected.seconds &&
          saved.label == selected.label) {
        selectedIndex = items.length;
      }
      if (playback.endSeconds > playback.startSeconds) items.add(playback);
    }
    if (items.isNotEmpty) {
      await _playSections(items, initialIndex: selectedIndex, random: false);
    }
  }

  Future<void> _playSections(
    List<PlaybackSection> items, {
    int initialIndex = 0,
    required bool random,
  }) async {
    if (items.isEmpty) return;
    randomMode = random;
    _queue = items;
    section = items[initialIndex];
    episode = section!.episode;
    final sources = items.map(_sourceForSection).toList(growable: false);
    await player.setAudioSource(
      ConcatenatingAudioSource(children: sources),
      initialIndex: initialIndex.clamp(0, sources.length - 1),
      initialPosition: Duration.zero,
    );
    state.recordPlayed(episode!.id);
    await player.play();
    notifyListeners();
  }

  AudioSource _sourceForSection(PlaybackSection item) {
    final media = _mediaItem(
      item.episode,
      item.isTopic ? '${item.episode.title} · ${item.title}' : item.episode.title,
      idSuffix: '${item.startSeconds}-${item.endSeconds}',
      duration: Duration(seconds: item.durationSeconds),
    );
    return ClippingAudioSource(
      child: AudioSource.uri(Uri.parse(item.episode.audioUrl)),
      start: Duration(seconds: item.startSeconds),
      end: Duration(seconds: item.endSeconds),
      tag: media,
    );
  }

  MediaItem _mediaItem(
    Episode value,
    String title, {
    required String idSuffix,
    Duration? duration,
  }) {
    return MediaItem(
      id: '${value.id}:$idSuffix',
      album: 'Coffee Break: Señal y Ruido',
      title: title,
      artist: value.participants.isEmpty
          ? 'Episodio ${value.number}${value.part}'
          : value.participants.join(', '),
      duration: duration,
      artUri: value.imageUrl.isEmpty ? null : Uri.tryParse(value.imageUrl),
    );
  }

  List<PlaybackSection> _sectionsForEpisode(Episode value) {
    if (value.audioUrl.isEmpty || value.durationSeconds <= 0) return const [];
    final topics = [...value.topics]..sort((a, b) => a.seconds.compareTo(b.seconds));
    final timed = <Topic>[];
    for (final topic in topics) {
      if (topic.title.isEmpty || topic.seconds < 0 || topic.seconds >= value.durationSeconds) continue;
      if (timed.any((item) => item.seconds == topic.seconds)) continue;
      timed.add(topic);
    }
    // Un único tema en 00:00 equivale al episodio completo, no a una sección.
    if (timed.length == 1 && timed.first.seconds == 0) return const [];
    final result = <PlaybackSection>[];
    for (var i = 0; i < timed.length; i++) {
      final start = timed[i].seconds;
      final end = i + 1 < timed.length ? timed[i + 1].seconds : value.durationSeconds;
      if (end <= start) continue;
      result.add(PlaybackSection(
        episode: value,
        title: timed[i].title,
        startSeconds: start,
        endSeconds: end,
      ));
    }
    return result;
  }

  void _onIndexChanged(int? index) {
    if (index == null || index < 0 || index >= _queue.length) return;
    final value = _queue[index];
    section = value;
    episode = value.episode;
    state.recordPlayed(value.episode.id);
    notifyListeners();
  }

  Future<void> toggle() => playing ? player.pause() : player.play();
  Future<void> seek(Duration value) => player.seek(value);
  Future<void> restart() => seek(Duration.zero);

  Future<void> skipBy(int seconds) async {
    final total = duration.inSeconds > 0
        ? duration.inSeconds
        : section?.durationSeconds ?? episode?.durationSeconds ?? 0;
    await seek(Duration(seconds: (position.inSeconds + seconds).clamp(0, total).toInt()));
  }

  Future<void> previous() async {
    if (position.inSeconds > 3 || !player.hasPrevious) {
      await restart();
    } else {
      await player.seekToPrevious();
    }
  }

  Future<void> next() async {
    if (player.hasNext) {
      await player.seekToNext();
      return;
    }
    if (episode == null) return;
    final currentIndex = state.episodes.indexWhere((item) => item.id == episode!.id);
    if (currentIndex >= 0 && currentIndex + 1 < state.episodes.length) {
      await play(state.episodes[currentIndex + 1]);
    }
  }

  void setSleepTimer(int? minutes) {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    if (minutes == null) {
      sleepEndsAt = null;
      notifyListeners();
      return;
    }
    sleepEndsAt = DateTime.now().add(Duration(minutes: minutes));
    _sleepTimer = Timer.periodic(const Duration(seconds: 1), (timer) async {
      if (sleepRemaining == Duration.zero) {
        timer.cancel();
        _sleepTimer = null;
        sleepEndsAt = null;
        await player.pause();
      }
      notifyListeners();
    });
    notifyListeners();
  }

  @override
  void dispose() {
    _sleepTimer?.cancel();
    _positionSub.cancel();
    _durationSub.cancel();
    _playerSub.cancel();
    _indexSub.cancel();
    player.dispose();
    super.dispose();
  }
}
