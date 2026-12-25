import 'package:flutter_test/flutter_test.dart';
import 'package:pod_stream/src/app_state.dart';
import 'package:pod_stream/src/models.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('batch playlist additions preserve order and ignore duplicates', () async {
    final state = AppState();
    await state.initialize(loadCatalog: false);
    final playlist = state.createPlaylist('Para escuchar');

    expect(state.addPlaylistItems(playlist.id, [
      PlaylistItem(episodeId: 'ep-1'),
      PlaylistItem(episodeId: 'ep-2'),
      PlaylistItem(episodeId: 'ep-1'),
    ]), 2);
    expect(playlist.items.map((item) => item.episodeId), ['ep-1', 'ep-2']);

    expect(state.addPlaylistItems(playlist.id, [
      PlaylistItem(episodeId: 'ep-2'),
      PlaylistItem(episodeId: 'ep-3'),
    ]), 1);
    expect(playlist.items.map((item) => item.episodeId), ['ep-1', 'ep-2', 'ep-3']);

    final reloaded = AppState();
    await reloaded.initialize(loadCatalog: false);
    expect(reloaded.playlists.single.items.map((item) => item.episodeId),
        ['ep-1', 'ep-2', 'ep-3']);
  });

  test('played and completed episode flags survive relaunch', () async {
    final state = AppState();
    await state.initialize(loadCatalog: false);
    state.recordPlayed('ep-1');
    state.recordPlayed('ep-2');
    state.recordPlayed('ep-1');
    state.markCompleted('ep-2');
    state.markCompleted('ep-2');

    expect(state.history, ['ep-1', 'ep-2']);
    expect(state.playedEpisodes, {'ep-1', 'ep-2'});
    expect(state.completedEpisodes, {'ep-2'});

    final reloaded = AppState();
    await reloaded.initialize(loadCatalog: false);
    expect(reloaded.history, ['ep-1', 'ep-2']);
    expect(reloaded.playedEpisodes, {'ep-1', 'ep-2'});
    expect(reloaded.completedEpisodes, {'ep-2'});
  });

  test('legacy history is migrated into the played filter', () async {
    SharedPreferences.setMockInitialValues({
      'history': ['old-episode'],
    });
    final state = AppState();
    await state.initialize(loadCatalog: false);
    expect(state.playedEpisodes, contains('old-episode'));
    expect(state.completedEpisodes, isEmpty);
  });
}
