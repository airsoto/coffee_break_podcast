import 'package:audio_service/audio_service.dart';
import 'package:just_audio/just_audio.dart' as ja;

/// Background playback with podcast-specific controls on iOS/Android.
///
/// Using audio_service directly is necessary because just_audio_background
/// advertises next/previous tracks instead of custom rewind/forward buttons.
class CoffeeBackgroundAudioHandler extends BaseAudioHandler with QueueHandler, SeekHandler {
  CoffeeBackgroundAudioHandler() {
    player.playbackEventStream.listen(_broadcastState);
    player.playingStream.listen((_) => _broadcastState(player.playbackEvent));
    player.sequenceStateStream.listen((sequence) {
      final sources = sequence?.effectiveSequence ?? const <ja.IndexedAudioSource>[];
      queue.add([
        for (final source in sources)
          if (source.tag is MediaItem) source.tag as MediaItem,
      ]);
      final tag = sequence?.currentSource?.tag;
      mediaItem.add(tag is MediaItem ? tag : null);
      _broadcastState(player.playbackEvent);
    });
  }

  final ja.AudioPlayer player = ja.AudioPlayer();

  @override
  Future<void> play() => player.play();

  @override
  Future<void> pause() => player.pause();

  @override
  Future<void> seek(Duration position) => player.seek(position);

  @override
  Future<void> rewind() => _seekRelative(-5);

  @override
  Future<void> fastForward() => _seekRelative(20);

  Future<void> _seekRelative(int seconds) {
    final target = player.position + Duration(seconds: seconds);
    final boundedStart = target.isNegative ? Duration.zero : target;
    final duration = player.duration;
    return player.seek(duration != null && boundedStart > duration ? duration : boundedStart);
  }

  @override
  Future<void> skipToNext() => player.seekToNext();

  @override
  Future<void> skipToPrevious() => player.seekToPrevious();

  @override
  Future<void> skipToQueueItem(int index) => player.seek(Duration.zero, index: index);

  @override
  Future<void> stop() async {
    await player.stop();
    await super.stop();
  }

  void _broadcastState(ja.PlaybackEvent event) {
    playbackState.add(playbackState.value.copyWith(
      // iOS uses these commands for the +/- 5/20 second lock-screen buttons.
      controls: [
        MediaControl.rewind,
        if (player.playing) MediaControl.pause else MediaControl.play,
        MediaControl.fastForward,
      ],
      systemActions: const {MediaAction.seek},
      androidCompactActionIndices: const [0, 1, 2],
      processingState: const {
        ja.ProcessingState.idle: AudioProcessingState.idle,
        ja.ProcessingState.loading: AudioProcessingState.loading,
        ja.ProcessingState.buffering: AudioProcessingState.buffering,
        ja.ProcessingState.ready: AudioProcessingState.ready,
        ja.ProcessingState.completed: AudioProcessingState.completed,
      }[player.processingState]!,
      playing: player.playing,
      updatePosition: player.position,
      bufferedPosition: player.bufferedPosition,
      speed: player.speed,
      queueIndex: player.currentIndex,
    ));
  }
}
