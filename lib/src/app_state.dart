import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'models.dart';
import 'repository.dart';

class AppState extends ChangeNotifier {
  final repository = CatalogRepository();
  late SharedPreferences _prefs;
  List<Episode> episodes = [];
  Set<String> favorites = {};
  List<Playlist> playlists = [];
  List<LocalNote> notes = [];
  Map<String, int> progress = {};
  List<String> history = [];
  Set<String> playedEpisodes = {};
  Set<String> completedEpisodes = {};
  bool loading = true, fromCache = false;
  String? error;
  DateTime? updatedAt;
  Future<void> initialize({bool loadCatalog = true}) async {
    _prefs = await SharedPreferences.getInstance();
    favorites = (_prefs.getStringList('favorites') ?? []).toSet();
    history = _prefs.getStringList('history') ?? [];
    playedEpisodes = {...?_prefs.getStringList('playedEpisodes'), ...history};
    completedEpisodes = (_prefs.getStringList('completedEpisodes') ?? []).toSet();
    try { progress = Map<String, dynamic>.from(jsonDecode(_prefs.getString('progress') ?? '{}')).map((k, v) => MapEntry(k, (v as num).toInt())); } catch (_) {}
    playlists = _decode('playlists').map(Playlist.fromJson).toList();
    notes = _decode('notes').map(LocalNote.fromJson).toList();
    if (loadCatalog) {
      await refresh();
    } else {
      loading = false;
      notifyListeners();
    }
  }
  List<Map<String, dynamic>> _decode(String key) { try { return (jsonDecode(_prefs.getString(key) ?? '[]') as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList(); } catch (_) { return []; } }
  Future<void> refresh({bool manual = false}) async {
    loading = true; error = null; notifyListeners();
    try { final r = await repository.load(forceRefresh: manual); episodes = r.episodes; fromCache = r.fromCache; updatedAt = r.updatedAt; }
    catch (_) { error = 'No se pudo cargar el catálogo. Conéctate a internet y vuelve a intentarlo.'; }
    loading = false; notifyListeners();
  }
  void toggleFavorite(String id) { favorites.contains(id) ? favorites.remove(id) : favorites.add(id); _prefs.setStringList('favorites', favorites.toList()); notifyListeners(); }
  void setProgress(String id, int seconds) { progress[id] = seconds; _prefs.setString('progress', jsonEncode(progress)); }
  void recordPlayed(String id) {
    if (playedEpisodes.add(id)) {
      _prefs.setStringList('playedEpisodes', playedEpisodes.toList());
    }
    history.remove(id);
    history.insert(0, id);
    if (history.length > 100) history.removeRange(100, history.length);
    _prefs.setStringList('history', history);
    notifyListeners();
  }

  void markCompleted(String id) {
    if (completedEpisodes.add(id)) {
      _prefs.setStringList('completedEpisodes', completedEpisodes.toList());
      notifyListeners();
    }
  }
  void addNote(String episodeId, int seconds, String text) { notes.add(LocalNote(id: DateTime.now().microsecondsSinceEpoch.toString(), episodeId: episodeId, seconds: seconds, text: text)); _saveNotes(); }
  void removeNote(String id) { notes.removeWhere((e) => e.id == id); _saveNotes(); }
  void _saveNotes() { _prefs.setString('notes', encodeList(notes.map((e) => e.toJson()))); notifyListeners(); }
  Playlist createPlaylist(String name, {PlaylistItem? initialItem}) {
    final playlist = Playlist(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      name: name,
      items: initialItem == null ? [] : [initialItem],
    );
    playlists.add(playlist);
    _savePlaylists();
    return playlist;
  }
  void createPlaylistFromSearch(String name, List<PlaylistItem> items) { playlists.add(Playlist(id: DateTime.now().microsecondsSinceEpoch.toString(), name: name, items: items)); _savePlaylists(); }
  void deletePlaylist(String id) { playlists.removeWhere((e) => e.id == id); _savePlaylists(); }
  void togglePlaylist(String playlistId, String episodeId, {int seconds = 0, String label = ''}) {
    final p = playlists.firstWhere((e) => e.id == playlistId);
    final index = p.items.indexWhere((e) => e.episodeId == episodeId && e.seconds == seconds);
    index >= 0 ? p.items.removeAt(index) : p.items.add(PlaylistItem(episodeId: episodeId, seconds: seconds, label: label));
    _savePlaylists();
  }
  void removePlaylistItem(String playlistId, PlaylistItem item) {
    final p = playlists.firstWhere((e) => e.id == playlistId);
    final index = p.items.indexWhere((e) => e.episodeId == item.episodeId && e.seconds == item.seconds && e.label == item.label);
    if (index >= 0) { p.items.removeAt(index); _savePlaylists(); }
  }
  void addPlaylistItem(String playlistId, PlaylistItem item, {int? index}) {
    final p = playlists.firstWhere((e) => e.id == playlistId);
    if (p.items.any((e) => e.episodeId == item.episodeId && e.seconds == item.seconds)) return;
    final position = index == null ? p.items.length : index.clamp(0, p.items.length);
    p.items.insert(position, item);
    _savePlaylists();
  }
  int addPlaylistItems(String playlistId, Iterable<PlaylistItem> items) {
    final playlist = playlists.firstWhere((item) => item.id == playlistId);
    var added = 0;
    for (final item in items) {
      final alreadySaved = playlist.items.any(
        (saved) => saved.episodeId == item.episodeId && saved.seconds == item.seconds,
      );
      if (!alreadySaved) {
        playlist.items.add(item);
        added++;
      }
    }
    if (added > 0) _savePlaylists();
    return added;
  }
  void _savePlaylists() { _prefs.setString('playlists', encodeList(playlists.map((e) => e.toJson()))); notifyListeners(); }
  Episode? byId(String id) { for (final e in episodes) { if (e.id == id) return e; } return null; }
}
