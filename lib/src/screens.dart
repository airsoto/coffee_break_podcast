import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'app_state.dart';
import 'audio_controller.dart';
import 'models.dart';

String clock(int seconds) { final h = seconds ~/ 3600, m = (seconds % 3600) ~/ 60, s = seconds % 60; return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}' : '$m:${s.toString().padLeft(2, '0')}'; }

class RootScreen extends StatefulWidget { const RootScreen({super.key}); @override State<RootScreen> createState() => _RootScreenState(); }
class _RootScreenState extends State<RootScreen> {
  int index = 0;
  @override Widget build(BuildContext context) {
    final pages = [const EpisodesScreen(), const SearchScreen(), const LibraryScreen(), const SettingsScreen()];
    return Scaffold(
      body: SafeArea(child: Column(children: [Expanded(child: IndexedStack(index: index, children: pages)), const MiniPlayer()])),
      bottomNavigationBar: NavigationBar(selectedIndex: index, onDestinationSelected: (v) => setState(() => index = v), destinations: const [
        NavigationDestination(icon: Icon(Icons.podcasts), label: 'Episodios'), NavigationDestination(icon: Icon(Icons.search), label: 'Buscar'), NavigationDestination(icon: Icon(Icons.bookmarks_outlined), label: 'Biblioteca'), NavigationDestination(icon: Icon(Icons.settings_outlined), label: 'Ajustes'),
      ]),
    );
  }
}

class EpisodesScreen extends StatefulWidget {
  const EpisodesScreen({super.key});
  @override State<EpisodesScreen> createState() => _EpisodesScreenState();
}


class _EpisodesScreenState extends State<EpisodesScreen> {
  bool gridView = true;
  bool selecting = false;
  String playedFilter = 'Todos';
  final Set<String> selectedIds = {};

  void _toggleSelection(String id) {
    setState(() {
      if (!selectedIds.add(id)) selectedIds.remove(id);
    });
  }

  Future<void> _saveSelection(AppState state) async {
    final episodes = state.episodes.where((item) => selectedIds.contains(item.id)).toList();
    if (episodes.isEmpty) return;
    final saved = await _addEpisodeSelectionToPlaylist(context, state, episodes);
    if (saved && mounted) {
      setState(() {
        selectedIds.clear();
        selecting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    if (state.loading && state.episodes.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (state.error != null && state.episodes.isEmpty) {
      return EmptyState(text: state.error!, action: () => state.refresh(manual: true));
    }
    final visible = state.episodes.where((item) {
      if (playedFilter == 'Reproducidos') return state.playedEpisodes.contains(item.id);
      if (playedFilter == 'No reproducidos') return !state.playedEpisodes.contains(item.id);
      if (playedFilter == 'Completados') return state.completedEpisodes.contains(item.id);
      return true;
    }).toList();

    return RefreshIndicator(
      onRefresh: () => state.refresh(manual: true),
      child: CustomScrollView(slivers: [
        SliverAppBar(
          pinned: true,
          expandedHeight: 168,
          title: const Text('Coffee Break'),
          actions: [
            IconButton(
              tooltip: selecting ? 'Salir de la selección' : 'Seleccionar varios episodios',
              icon: Icon(selecting ? Icons.close : Icons.checklist),
              onPressed: () => setState(() {
                selecting = !selecting;
                selectedIds.clear();
              }),
            ),
            IconButton(tooltip: 'Temas al azar', icon: const Icon(Icons.shuffle), onPressed: () => _playRandomTopics(context)),
            IconButton(tooltip: gridView ? 'Ver como lista' : 'Ver en recuadros', icon: Icon(gridView ? Icons.view_list : Icons.grid_view), onPressed: () => setState(() => gridView = !gridView)),
            IconButton(tooltip: 'Información del podcast', icon: const Icon(Icons.info_outline), onPressed: () => _showPodcastInfo(context, state)),
          ],
          flexibleSpace: FlexibleSpaceBar(background: Stack(fit: StackFit.expand, children: [
            Image.asset('assets/images/coffee_break_star_banner.png', fit: BoxFit.cover, alignment: Alignment.centerRight),
            const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x55000000), Color(0xDD09090D)]))),
            Positioned(left: 16, right: 16, bottom: 18, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Señal y Ruido Podcast', style: Theme.of(context).textTheme.titleLarge?.copyWith(color: Colors.white, fontWeight: FontWeight.w700)),
              const SizedBox(height: 3),
              Text('${state.episodes.length} episodios${state.fromCache ? ' · sin conexión' : ''}', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.white70)),
            ])),
          ])),
        ),
        SliverToBoxAdapter(child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
          child: Column(children: [
            Row(children: [
              const Text('Mostrar: '),
              const SizedBox(width: 8),
              Expanded(child: DropdownButtonHideUnderline(child: DropdownButton<String>(
                isExpanded: true,
                value: playedFilter,
                items: const ['Todos', 'Reproducidos', 'No reproducidos', 'Completados']
                    .map((value) => DropdownMenuItem(value: value, child: Text(value)))
                    .toList(),
                onChanged: (value) => setState(() => playedFilter = value ?? 'Todos'),
              ))),
              const SizedBox(width: 10),
              Text('${visible.length}', style: Theme.of(context).textTheme.labelMedium),
            ]),
            if (selecting) Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(children: [
                Expanded(child: Text('${selectedIds.length} seleccionados', style: const TextStyle(fontWeight: FontWeight.w700))),
                TextButton(
                  onPressed: () => setState(() {
                    final allSelected = visible.isNotEmpty && visible.every((item) => selectedIds.contains(item.id));
                    if (allSelected) {
                      for (final item in visible) { selectedIds.remove(item.id); }
                    } else {
                      selectedIds.addAll(visible.map((item) => item.id));
                    }
                  }),
                  child: Text(visible.isNotEmpty && visible.every((item) => selectedIds.contains(item.id)) ? 'Ninguno' : 'Todos'),
                ),
                FilledButton.icon(
                  onPressed: selectedIds.isEmpty ? null : () => _saveSelection(state),
                  icon: const Icon(Icons.playlist_add),
                  label: const Text('A lista'),
                ),
              ]),
            ),
          ]),
        )),
        if (visible.isEmpty)
          const SliverFillRemaining(hasScrollBody: false, child: Center(child: Text('No hay episodios para este filtro.')))
        else if (gridView)
          SliverLayoutBuilder(builder: (context, constraints) {
            final width = constraints.crossAxisExtent;
            final columns = width < 360 ? 1 : (width < 900 ? 2 : 3);
            return SliverPadding(
              padding: const EdgeInsets.fromLTRB(10, 10, 10, 20),
              sliver: SliverGrid.builder(
                itemCount: visible.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                  mainAxisExtent: columns == 1 ? 390 : (columns == 2 ? 340 : 420),
                ),
                itemBuilder: (_, i) => EpisodeGridCard(
                  episode: visible[i],
                  selectionMode: selecting,
                  selected: selectedIds.contains(visible[i].id),
                  onToggleSelected: () => _toggleSelection(visible[i].id),
                ),
              ),
            );
          })
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 20),
            sliver: SliverList.builder(
              itemCount: visible.length,
              itemBuilder: (_, i) => EpisodeTile(
                episode: visible[i],
                selectionMode: selecting,
                selected: selectedIds.contains(visible[i].id),
                onToggleSelected: () => _toggleSelection(visible[i].id),
              ),
            ),
          ),
      ]),
    );
  }
}

class _SearchPartHit {
  const _SearchPartHit(this.episode, this.topic);
  final Episode episode;
  final Topic topic;
}

class SearchScreen extends StatefulWidget { const SearchScreen({super.key}); @override State<SearchScreen> createState() => _SearchScreenState(); }
class _SearchScreenState extends State<SearchScreen> {
  String query = '', participant = 'Todos'; int year = 0; bool gridView = false;
  @override Widget build(BuildContext context) {
    final all = context.watch<AppState>().episodes;
    final years = all.map((e) => e.year).where((e) => e > 0).toSet().toList()..sort((a,b) => b.compareTo(a));
    final participants = all.expand((e) => e.participants).toSet().toList()..sort();
    final q = _searchText(query);
    final filteredEpisodes = all.where((e) => (year == 0 || e.year == year) && (participant == 'Todos' || e.participants.contains(participant)));
    final searchActive = q.isNotEmpty || year != 0 || participant != 'Todos';
    final results = <_SearchPartHit>[
      if (searchActive)
        for (final episode in filteredEpisodes)
          for (final item in episode.topics)
            if (q.isEmpty || _searchText(item.title).contains(q)) _SearchPartHit(episode, item),
    ];
    return Column(children: [
      Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 8), child: SearchBar(hintText: 'Buscar una sección o tema…', leading: const Icon(Icons.search), onChanged: (v) => setState(() => query = v))),
      SizedBox(height: 52, child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
        FilterMenu(label: year == 0 ? 'Año' : '$year', values: ['Todos', ...years.map((e) => '$e')], onSelected: (v) => setState(() => year = int.tryParse(v) ?? 0)),
        FilterMenu(label: participant == 'Todos' ? 'Participante' : participant, values: ['Todos', ...participants], onSelected: (v) => setState(() => participant = v)),
      ])),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Row(children: [
        Expanded(child: Text('${results.length} secciones')),
        IconButton(tooltip: 'Temas al azar', onPressed: () => _playRandomTopics(context), icon: const Icon(Icons.shuffle)),
        IconButton(tooltip: gridView ? 'Ver como lista' : 'Ver en columnas', onPressed: () => setState(() => gridView = !gridView), icon: Icon(gridView ? Icons.view_list : Icons.grid_view)),
        if (results.isNotEmpty) IconButton(tooltip: 'Crear lista con los resultados', onPressed: () => _createSearchPlaylist(context, context.read<AppState>(), results, query.trim()), icon: const Icon(Icons.playlist_add)),
      ])),
      Expanded(child: results.isEmpty
        ? Center(child: Text(searchActive ? 'No se encontraron secciones coincidentes.' : 'Escribe un término o selecciona un filtro.'))
        : gridView
          ? GridView.builder(
              padding: const EdgeInsets.all(8),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                 crossAxisCount: MediaQuery.sizeOf(context).width < 360 ? 1 : (MediaQuery.sizeOf(context).width < 900 ? 2 : 3),
                 crossAxisSpacing: 8,
                 mainAxisSpacing: 8,
                 mainAxisExtent: MediaQuery.sizeOf(context).width < 360 ? 375 : 330,
               ),
              itemCount: results.length,
              itemBuilder: (_, i) => _SearchPartCard(hit: results[i]),
            )
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
              itemCount: results.length,
              itemBuilder: (_, i) => _SearchPartListTile(hit: results[i]),
            )),
    ]);
  }
}

String _searchText(String value) => value.toLowerCase()
  .replaceAll(RegExp('[áàäâ]'), 'a').replaceAll(RegExp('[éèëê]'), 'e')
  .replaceAll(RegExp('[íìïî]'), 'i').replaceAll(RegExp('[óòöô]'), 'o')
  .replaceAll(RegExp('[úùüû]'), 'u').replaceAll('ñ', 'n');

class FilterMenu extends StatelessWidget { const FilterMenu({super.key, required this.label, required this.values, required this.onSelected}); final String label; final List<String> values; final ValueChanged<String> onSelected;
  @override Widget build(BuildContext context) => Padding(padding: const EdgeInsets.only(right: 8), child: MenuAnchor(builder: (_, c, __) => ActionChip(label: Text(label, overflow: TextOverflow.ellipsis), onPressed: c.open), menuChildren: values.map((v) => MenuItemButton(onPressed: () => onSelected(v), child: SizedBox(width: 210, child: Text(v, overflow: TextOverflow.ellipsis)))).toList()));
}


class EpisodeTile extends StatelessWidget {
  const EpisodeTile({
    super.key,
    required this.episode,
    this.selectionMode = false,
    this.selected = false,
    this.onToggleSelected,
  });

  final Episode episode;
  final bool selectionMode;
  final bool selected;
  final VoidCallback? onToggleSelected;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final progress = state.progress[episode.id] ?? 0;
    final played = state.playedEpisodes.contains(episode.id);
    final completed = state.completedEpisodes.contains(episode.id);
    const compact = BoxConstraints(minWidth: 44, minHeight: 44);

    return Card(child: InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: selectionMode
          ? onToggleSelected
          : () => Navigator.push(context, MaterialPageRoute(builder: (_) => EpisodeDetail(episode: episode))),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: episode.imageUrl.isEmpty
                  ? const ColoredBox(color: Color(0xFF2C2925), child: SizedBox(width: 68, height: 68, child: Icon(Icons.podcasts)))
                  : Image.network(episode.imageUrl, width: 68, height: 68, fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const SizedBox(width: 68, height: 68, child: Icon(Icons.podcasts))),
            ),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(episode.title, softWrap: true, style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Text([
                if (episode.published != null) DateFormat('dd/MM/yyyy').format(episode.published!),
                if (episode.part.isNotEmpty) 'Parte ${episode.part}',
                clock(episode.durationSeconds),
              ].join(' · '), style: Theme.of(context).textTheme.bodySmall),
              if (completed) const Text('Completado ✓', style: TextStyle(color: Color(0xFF83CBAF), fontSize: 12))
              else if (played) const Text('Reproducido', style: TextStyle(color: Color(0xFFD89B52), fontSize: 12)),
              if (progress > 0) Padding(
                padding: const EdgeInsets.only(top: 8),
                child: LinearProgressIndicator(
                  value: episode.durationSeconds > 0
                      ? (progress / episode.durationSeconds).clamp(0, 1).toDouble()
                      : 0,
                ),
              ),
            ])),
            if (selectionMode) Checkbox(value: selected, onChanged: (_) => onToggleSelected?.call()),
          ]),
          if (!selectionMode)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Wrap(alignment: WrapAlignment.spaceEvenly, spacing: 12, children: [
                IconButton(constraints: compact, tooltip: 'Información y capítulos',
                  onPressed: () => _showEpisodeTopics(context, episode), icon: const Icon(Icons.info_outline, size: 25)),
                IconButton(constraints: compact, tooltip: 'Reproducir',
                  onPressed: () => context.read<AudioController>().play(episode), icon: const Icon(Icons.play_circle_fill, size: 29)),
                IconButton(constraints: compact, tooltip: 'Favorito',
                  onPressed: () => state.toggleFavorite(episode.id),
                  icon: Icon(state.favorites.contains(episode.id) ? Icons.favorite : Icons.favorite_border, size: 25)),
                IconButton(constraints: compact, tooltip: 'Añadir a lista',
                  onPressed: () => _playlistSheet(context, state, episode), icon: const Icon(Icons.playlist_add, size: 25)),
              ]),
            ),
        ]),
      ),
    ));
  }
}


class _SearchPartCard extends StatelessWidget {
  const _SearchPartCard({required this.hit});
  final _SearchPartHit hit;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final episode = hit.episode;
    final topic = hit.topic;
    const buttonSize = BoxConstraints(minWidth: 44, minHeight: 44);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.read<AudioController>().playTopic(episode, topic),
        child: Padding(padding: const EdgeInsets.all(8), child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(children: [
              AspectRatio(
                aspectRatio: 1.65,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(7),
                  child: episode.imageUrl.isEmpty
                      ? const ColoredBox(color: Color(0xFF2C2925), child: Icon(Icons.podcasts))
                      : Image.network(episode.imageUrl, fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => const ColoredBox(color: Color(0xFF2C2925), child: Icon(Icons.podcasts))),
                ),
              ),
              Positioned(top: 2, right: 2, child: Material(
                color: const Color(0xCC151311),
                borderRadius: BorderRadius.circular(24),
                child: IconButton(
                  constraints: buttonSize,
                  tooltip: 'Añadir capítulo a lista',
                  icon: const Icon(Icons.playlist_add, size: 25),
                  onPressed: () => _playlistSheet(context, state, episode, seconds: topic.seconds, label: topic.title),
                ),
              )),
            ]),
            const SizedBox(height: 8),
            Expanded(child: SingleChildScrollView(child: Text(
              topic.title,
              softWrap: true,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700, height: 1.2),
            ))),
            const SizedBox(height: 4),
            Text('Ep. ${episode.number}${episode.part} · ${clock(topic.seconds)}',
              maxLines: 1, overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall),
            Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
              IconButton(constraints: buttonSize, padding: EdgeInsets.zero, iconSize: 26,
                tooltip: 'Información del episodio', icon: const Icon(Icons.info_outline),
                onPressed: () => _showEpisodeTopics(context, episode)),
              IconButton(constraints: buttonSize, padding: EdgeInsets.zero, iconSize: 29,
                tooltip: 'Reproducir capítulo', icon: const Icon(Icons.play_circle_fill),
                onPressed: () => context.read<AudioController>().playTopic(episode, topic)),
              IconButton(constraints: buttonSize, padding: EdgeInsets.zero, iconSize: 26,
                tooltip: 'Favorito', icon: Icon(state.favorites.contains(episode.id) ? Icons.favorite : Icons.favorite_border),
                onPressed: () => state.toggleFavorite(episode.id)),
            ]),
          ],
        )),
      ),
    );
  }
}

class _SearchPartListTile extends StatelessWidget {
  const _SearchPartListTile({required this.hit});
  final _SearchPartHit hit;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final episode = hit.episode;
    final topic = hit.topic;
    return Card(child: ListTile(
      contentPadding: const EdgeInsets.fromLTRB(10, 5, 4, 5),
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: episode.imageUrl.isEmpty
          ? const SizedBox(width: 54, height: 54, child: ColoredBox(color: Color(0xFF2C2925), child: Icon(Icons.podcasts)))
          : Image.network(episode.imageUrl, width: 54, height: 54, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox(width: 54, height: 54, child: Icon(Icons.podcasts))),
      ),
      title: Text(topic.title, softWrap: true, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text('${episode.title} · Ep. ${episode.number}${episode.part} · ${clock(topic.seconds)}'),
      onTap: () => context.read<AudioController>().playTopic(episode, topic),
      trailing: Wrap(spacing: 0, children: [
        IconButton(tooltip: 'Reproducir sección', onPressed: () => context.read<AudioController>().playTopic(episode, topic), icon: const Icon(Icons.play_circle_fill)),
        IconButton(tooltip: 'Favorito', onPressed: () => state.toggleFavorite(episode.id), icon: Icon(state.favorites.contains(episode.id) ? Icons.favorite : Icons.favorite_border)),
        IconButton(tooltip: 'Añadir sección a una lista', onPressed: () => _playlistSheet(context, state, episode, seconds: topic.seconds, label: topic.title), icon: const Icon(Icons.add_circle_outline)),
      ]),
    ));
  }
}


class EpisodeGridCard extends StatelessWidget {
  const EpisodeGridCard({
    super.key,
    required this.episode,
    this.selectionMode = false,
    this.selected = false,
    this.onToggleSelected,
  });

  final Episode episode;
  final bool selectionMode;
  final bool selected;
  final VoidCallback? onToggleSelected;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final played = state.playedEpisodes.contains(episode.id);
    final completed = state.completedEpisodes.contains(episode.id);
    const buttonSize = BoxConstraints(minWidth: 44, minHeight: 44);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: selectionMode
            ? onToggleSelected
            : () => Navigator.push(context, MaterialPageRoute(builder: (_) => EpisodeDetail(episode: episode))),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Stack(children: [
              AspectRatio(
                aspectRatio: 1.65,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(7),
                  child: episode.imageUrl.isEmpty
                      ? const ColoredBox(color: Color(0xFF2C2925), child: Icon(Icons.podcasts))
                      : Image.network(episode.imageUrl, fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => const ColoredBox(color: Color(0xFF2C2925), child: Icon(Icons.podcasts))),
                ),
              ),
              if (selectionMode)
                Positioned(top: 2, right: 2, child: ColoredBox(
                  color: const Color(0xBB151311),
                  child: Checkbox(value: selected, onChanged: (_) => onToggleSelected?.call()),
                ))
              else
                Positioned(top: 2, right: 2, child: Material(
                  color: const Color(0xCC151311),
                  borderRadius: BorderRadius.circular(24),
                  child: IconButton(
                    tooltip: 'Añadir a lista',
                    constraints: buttonSize,
                    onPressed: () => _playlistSheet(context, state, episode),
                    icon: const Icon(Icons.playlist_add, size: 25),
                  ),
                )),
            ]),
            const SizedBox(height: 8),
            Expanded(child: SingleChildScrollView(
              child: Text(
                episode.title,
                softWrap: true,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700, height: 1.2),
              ),
            )),
            const SizedBox(height: 4),
            Row(children: [
              if (played) Padding(
                padding: const EdgeInsets.only(right: 4),
                child: Icon(completed ? Icons.check_circle : Icons.history, size: 16,
                  color: completed ? const Color(0xFF83CBAF) : const Color(0xFFD89B52)),
              ),
              Expanded(child: Text(
                [if (episode.published != null) DateFormat('dd/MM/yy').format(episode.published!), clock(episode.durationSeconds)].join(' · '),
                maxLines: 1, overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall,
              )),
            ]),
            if (!selectionMode) Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                IconButton(constraints: buttonSize, padding: EdgeInsets.zero, iconSize: 26,
                  tooltip: 'Información y capítulos', onPressed: () => _showEpisodeTopics(context, episode),
                  icon: const Icon(Icons.info_outline)),
                IconButton(constraints: buttonSize, padding: EdgeInsets.zero, iconSize: 29,
                  tooltip: 'Reproducir', onPressed: () => context.read<AudioController>().play(episode),
                  icon: const Icon(Icons.play_circle_fill)),
                IconButton(constraints: buttonSize, padding: EdgeInsets.zero, iconSize: 26,
                  tooltip: 'Favorito', onPressed: () => state.toggleFavorite(episode.id),
                  icon: Icon(state.favorites.contains(episode.id) ? Icons.favorite : Icons.favorite_border)),
              ],
            ),
          ]),
        ),
      ),
    );
  }
}

class EpisodeDetail extends StatelessWidget {
  const EpisodeDetail({super.key, required this.episode}); final Episode episode;
  @override Widget build(BuildContext context) { final state = context.watch<AppState>(); final notes = state.notes.where((n) => n.episodeId == episode.id).toList();
    return Scaffold(appBar: AppBar(title: Text('Ep. ${episode.number}${episode.part}'), actions: [IconButton(onPressed: () => state.toggleFavorite(episode.id), icon: Icon(state.favorites.contains(episode.id) ? Icons.favorite : Icons.favorite_border)), IconButton(onPressed: () => _playlistSheet(context, state, episode), icon: const Icon(Icons.playlist_add))]), body: ListView(padding: const EdgeInsets.all(16), children: [
      Text(episode.title, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)), const SizedBox(height: 8), Text(episode.participants.join(' · ')), const SizedBox(height: 16), FilledButton.icon(onPressed: () => context.read<AudioController>().play(episode), icon: const Icon(Icons.play_arrow), label: const Text('Reproducir / continuar')),
      const SectionTitle('Temas'), if (episode.topics.isEmpty) const Text('No hay temas en este episodio.') else ...episode.topics.map((t) => ListTile(contentPadding: EdgeInsets.zero, leading: CircleAvatar(child: Text(clock(t.seconds), style: const TextStyle(fontSize: 10))), title: Text(t.title), trailing: Row(mainAxisSize: MainAxisSize.min, children: [IconButton(tooltip: 'Añadir sección a lista', icon: const Icon(Icons.add_circle_outline), onPressed: () => _playlistSheet(context, state, episode, seconds: t.seconds, label: t.title)), const Icon(Icons.play_arrow)]), onTap: () => context.read<AudioController>().playTopic(episode, t))),
      const SectionTitle('Papers y referencias'), if (episode.references.isEmpty) const Text('No constan referencias en el JSON actual.') else ...episode.references.map((r) => ListTile(contentPadding: EdgeInsets.zero, title: Text(r.title.isEmpty ? r.doi : r.title), subtitle: Text([if(r.doi.isNotEmpty) 'DOI: ${r.doi}', r.text].where((e)=>e.isNotEmpty).join('\n')), trailing: r.url.isEmpty ? null : const Icon(Icons.open_in_new), onTap: r.url.isEmpty ? null : () => launchUrl(Uri.parse(r.url)))),
      const SectionTitle('Notas locales'), ...notes.map((n) => ListTile(contentPadding: EdgeInsets.zero, leading: Text(clock(n.seconds)), title: Text(n.text), trailing: IconButton(icon: const Icon(Icons.delete_outline), onPressed: () => state.removeNote(n.id)))), OutlinedButton.icon(onPressed: () => _noteDialog(context, state, episode), icon: const Icon(Icons.note_add_outlined), label: const Text('Añadir nota en el momento actual')),
      const SectionTitle('Descripción'), SelectableText(episode.description), if (episode.pageUrl.isNotEmpty) TextButton.icon(onPressed: () => launchUrl(Uri.parse(episode.pageUrl)), icon: const Icon(Icons.open_in_new), label: const Text('Abrir página del episodio')),
    ]));
  }
}

class LibraryScreen extends StatelessWidget {
  const LibraryScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final favorites = state.episodes.where((e) => state.favorites.contains(e.id)).toList();
    return DefaultTabController(
      length: 3,
      child: Column(children: [
        const Material(child: TabBar(tabs: [Tab(text: 'Favoritos'), Tab(text: 'Listas'), Tab(text: 'Historial')])),
        Expanded(child: TabBarView(children: [
          EpisodeList(items: favorites, empty: 'Aún no hay favoritos.'),
          ListView(padding: const EdgeInsets.all(16), children: [
            FilledButton.icon(onPressed: () => _createPlaylist(context, state), icon: const Icon(Icons.add), label: const Text('Nueva lista')),
            const SizedBox(height: 8),
            ...state.playlists.map((playlist) => Card(child: ExpansionTile(
              title: Text(playlist.name, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text('${playlist.items.length} elementos · desliza a la derecha para eliminar'),
              trailing: IconButton(tooltip: 'Eliminar lista', icon: const Icon(Icons.delete_outline), onPressed: () => _confirmDeletePlaylist(context, state, playlist)),
              children: [
                if (playlist.items.isEmpty)
                  const Padding(padding: EdgeInsets.all(20), child: Text('Esta lista está vacía. Añade fragmentos desde Buscar.'))
                else
                  ListTile(
                    leading: const CircleAvatar(child: Icon(Icons.play_arrow)),
                    title: const Text('Reproducir la lista'),
                    subtitle: const Text('Comenzar por el primer elemento'),
                    onTap: () => context.read<AudioController>().playPlaylist(playlist, playlist.items.first),
                  ),
                for (var index = 0; index < playlist.items.length; index++)
                  _PlaylistItemTile(playlist: playlist, item: playlist.items[index], index: index),
              ],
            ))),
          ]),
          const _PlayedEpisodesTab(),
        ])),
      ]),
    );
  }
}


class _PlayedEpisodesTab extends StatefulWidget {
  const _PlayedEpisodesTab();
  @override
  State<_PlayedEpisodesTab> createState() => _PlayedEpisodesTabState();
}

class _PlayedEpisodesTabState extends State<_PlayedEpisodesTab> {
  bool completedOnly = false;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final ids = completedOnly ? state.completedEpisodes : state.playedEpisodes;
    final episodes = state.episodes.where((episode) => ids.contains(episode.id)).toList();
    episodes.sort((a, b) {
      final ai = state.history.indexOf(a.id);
      final bi = state.history.indexOf(b.id);
      if (ai == -1 && bi == -1) return 0;
      if (ai == -1) return 1;
      if (bi == -1) return -1;
      return ai.compareTo(bi);
    });
    return Column(children: [
      Padding(
        padding: const EdgeInsets.all(12),
        child: SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('Reproducidos'), icon: Icon(Icons.history)),
            ButtonSegment(value: true, label: Text('Completados'), icon: Icon(Icons.check_circle_outline)),
          ],
          selected: {completedOnly},
          onSelectionChanged: (choice) => setState(() => completedOnly = choice.first),
        ),
      ),
      Expanded(child: EpisodeList(
        items: episodes,
        empty: completedOnly
            ? 'Aún no has terminado ningún episodio.'
            : 'Los episodios aparecerán aquí al comenzar a reproducirlos.',
      )),
    ]);
  }
}

class _PlaylistItemTile extends StatelessWidget {
  const _PlaylistItemTile({required this.playlist, required this.item, required this.index});
  final Playlist playlist;
  final PlaylistItem item;
  final int index;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final episode = state.byId(item.episodeId);
    if (episode == null) return const SizedBox.shrink();
    return Dismissible(
      key: ValueKey('${playlist.id}:${item.episodeId}:${item.seconds}:${item.label}'),
      direction: DismissDirection.startToEnd,
      background: Container(
        color: Theme.of(context).colorScheme.errorContainer,
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 22),
        child: Row(children: [Icon(Icons.delete_outline, color: Theme.of(context).colorScheme.onErrorContainer), const SizedBox(width: 10), Text('Eliminar de la lista', style: TextStyle(color: Theme.of(context).colorScheme.onErrorContainer, fontWeight: FontWeight.w700))]),
      ),
      onDismissed: (_) => _removePlaylistItemWithUndo(context, state, playlist, item, index),
      child: ListTile(
        title: Text(item.label.isEmpty ? episode.title : item.label),
        subtitle: Text(item.seconds > 0 ? '${episode.title} · ${clock(item.seconds)}' : episode.title),
        leading: const Icon(Icons.play_circle_outline),
        trailing: IconButton(tooltip: 'Quitar de la lista', icon: const Icon(Icons.remove_circle_outline), onPressed: () => _removePlaylistItemWithUndo(context, state, playlist, item, index)),
        onTap: () => context.read<AudioController>().playPlaylist(playlist, item),
      ),
    );
  }
}

class EpisodeList extends StatelessWidget { const EpisodeList({super.key, required this.items, required this.empty}); final List<Episode> items; final String empty; @override Widget build(BuildContext c) => items.isEmpty ? Center(child: Text(empty)) : ListView.builder(padding: const EdgeInsets.all(12), itemCount: items.length, itemBuilder: (_,i)=>EpisodeTile(episode:items[i])); }
class SettingsScreen extends StatelessWidget { const SettingsScreen({super.key}); @override Widget build(BuildContext context) { final s=context.watch<AppState>(); return ListView(padding:const EdgeInsets.all(20),children:[Text('Ajustes',style:Theme.of(context).textTheme.headlineMedium),const SizedBox(height:24),ListTile(leading:const Icon(Icons.cloud_sync),title:const Text('Actualizar catálogo'),subtitle:Text(s.updatedAt == null ? 'Nunca' : '${s.fromCache ? 'Caché' : 'Red'} · ${DateFormat('dd/MM/yyyy HH:mm').format(s.updatedAt!)}'),trailing:s.loading?const CircularProgressIndicator():const Icon(Icons.refresh),onTap:s.loading?null:()=>s.refresh(manual:true)),const ListTile(leading:Icon(Icons.offline_bolt),title:Text('Modo offline'),subtitle:Text('El catálogo, favoritos, listas, notas, historial y progreso se conservan localmente. El audio requiere conexión.')),const ListTile(leading:Icon(Icons.info_outline),title:Text('Fuente de datos'),subtitle:Text('JSON remoto de Coffee Break · sin datos incrustados'))]); } }

class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key});
  @override Widget build(BuildContext context) {
    final a = context.watch<AudioController>();
    if (a.episode == null) return const SizedBox.shrink();
    final max = (a.duration.inMilliseconds > 0 ? a.duration.inMilliseconds : a.episode!.durationSeconds * 1000).toDouble();
    return Material(color: const Color(0xFF24201C), child: SafeArea(top: false, child: Column(mainAxisSize: MainAxisSize.min, children: [
      Slider(value: a.position.inMilliseconds.clamp(0, max.toInt()).toDouble(), max: max <= 0 ? 1 : max, onChanged: (v) => a.seek(Duration(milliseconds: v.toInt()))),
      Padding(padding: const EdgeInsets.fromLTRB(14, 0, 8, 0), child: Row(children: [
        if (a.randomMode) const Padding(padding: EdgeInsets.only(right: 7), child: Icon(Icons.shuffle, size: 18, color: Color(0xFFD89B52))),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 112),
            child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(a.displayTitle, softWrap: true, style: const TextStyle(fontWeight: FontWeight.w700)),
              Text([if (a.displaySubtitle.isNotEmpty) a.displaySubtitle, '${clock(a.position.inSeconds)} / ${clock((max / 1000).round())}'].join(' · '),
                softWrap: true, style: Theme.of(context).textTheme.labelSmall),
            ])),
          ),
        ])),
        PopupMenuButton<int>(
          tooltip: 'Temporizador de apagado',
          icon: Stack(clipBehavior: Clip.none, children: [
            Icon(a.sleepRemaining == null ? Icons.bedtime_outlined : Icons.bedtime, color: a.sleepRemaining == null ? null : const Color(0xFFD89B52)),
            if (a.sleepRemaining != null) Positioned(right: -7, bottom: -6, child: Text('${a.sleepRemaining!.inMinutes + 1}', style: const TextStyle(fontSize: 8, fontWeight: FontWeight.bold))),
          ]),
          onSelected: (minutes) => a.setSleepTimer(minutes == 0 ? null : minutes),
          itemBuilder: (_) => const [
            PopupMenuItem(value: 5, child: Text('Apagar en 5 minutos')),
            PopupMenuItem(value: 10, child: Text('Apagar en 10 minutos')),
            PopupMenuItem(value: 15, child: Text('Apagar en 15 minutos')),
            PopupMenuItem(value: 30, child: Text('Apagar en 30 minutos')),
            PopupMenuItem(value: 60, child: Text('Apagar en 60 minutos')),
            PopupMenuDivider(),
            PopupMenuItem(value: 0, child: Text('Cancelar temporizador')),
          ],
        ),
      ])),
      Padding(padding: const EdgeInsets.fromLTRB(8, 0, 8, 7), child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
        IconButton(tooltip: 'Tema anterior o volver al inicio', icon: const Icon(Icons.skip_previous), iconSize: 31, onPressed: a.previous),
        IconButton(tooltip: 'Volver al inicio', icon: const Icon(Icons.restart_alt), iconSize: 30, onPressed: a.restart),
        IconButton(tooltip: 'Atrás 5 segundos', icon: const Icon(Icons.replay_5), iconSize: 34, onPressed: () => a.skipBy(-5)),
        IconButton(tooltip: a.playing ? 'Pausar' : 'Reproducir', icon: Icon(a.playing ? Icons.pause_circle_filled : Icons.play_circle_fill), iconSize: 48, onPressed: a.toggle),
        IconButton(tooltip: 'Adelante 20 segundos', icon: Stack(alignment: Alignment.center, children: [Transform.flip(flipX: true, child: const Icon(Icons.replay, size: 34)), const Text('20', style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold))]), onPressed: () => a.skipBy(20)),
        IconButton(tooltip: 'Siguiente tema', icon: const Icon(Icons.skip_next), iconSize: 31, onPressed: a.next),
      ])),
    ])));
  }
}

Future<void> _playRandomTopics(BuildContext context) async {
  final count = await context.read<AudioController>().playRandomTopics();
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(count == 0
    ? 'No hay secciones minutadas que se puedan reproducir al azar.'
    : 'Reproducción aleatoria preparada con $count temas.')));
}
class SectionTitle extends StatelessWidget { const SectionTitle(this.text,{super.key}); final String text; @override Widget build(BuildContext c)=>Padding(padding:const EdgeInsets.only(top:28,bottom:8),child:Text(text,style:Theme.of(c).textTheme.titleLarge?.copyWith(fontWeight:FontWeight.bold))); }
class EmptyState extends StatelessWidget { const EmptyState({super.key,required this.text,required this.action}); final String text; final VoidCallback action; @override Widget build(BuildContext c)=>Center(child:Padding(padding:const EdgeInsets.all(30),child:Column(mainAxisSize:MainAxisSize.min,children:[Text(text,textAlign:TextAlign.center),const SizedBox(height:16),FilledButton(onPressed:action,child:const Text('Reintentar'))]))); }

Future<void> _noteDialog(BuildContext context, AppState s, Episode e) async { final c=TextEditingController(); final a=context.read<AudioController>(); final seconds=a.episode?.id==e.id?a.position.inSeconds:(s.progress[e.id]??0); await showDialog(context:context,builder:(x)=>AlertDialog(title:Text('Nota en ${clock(seconds)}'),content:TextField(controller:c,autofocus:true,maxLines:3,decoration:const InputDecoration(hintText:'Tu nota o tema local')),actions:[TextButton(onPressed:()=>Navigator.pop(x),child:const Text('Cancelar')),FilledButton(onPressed:(){if(c.text.trim().isNotEmpty)s.addNote(e.id,seconds,c.text.trim());Navigator.pop(x);},child:const Text('Guardar'))])); }
Future<Playlist?> _createPlaylist(BuildContext context, AppState state, {PlaylistItem? initialItem}) async {
  final controller = TextEditingController();
  final name = await showDialog<String>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: const Text('Nueva lista'),
      content: TextField(controller: controller, autofocus: true, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(labelText: 'Nombre de la lista')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Cancelar')),
        FilledButton(onPressed: () { if (controller.text.trim().isNotEmpty) Navigator.pop(dialog, controller.text.trim()); }, child: const Text('Crear')),
      ],
    ),
  );
  controller.dispose();
  if (name == null) return null;
  final playlist = state.createPlaylist(name, initialItem: initialItem);
  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(initialItem == null ? 'Lista “$name” creada.' : 'Fragmento añadido a la nueva lista “$name”.')));
  return playlist;
}


Future<bool> _addEpisodeSelectionToPlaylist(
  BuildContext context,
  AppState state,
  List<Episode> episodes,
) async {
  if (episodes.isEmpty) return false;
  final selectedList = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (sheet) => SafeArea(child: ListView(
      shrinkWrap: true,
      children: [
        ListTile(
          title: Text('Añadir ${episodes.length} episodios'),
          subtitle: const Text('Elige una lista de reproducción o crea otra.'),
        ),
        ListTile(
          leading: const Icon(Icons.add_circle_outline),
          title: const Text('Crear una lista nueva'),
          onTap: () => Navigator.pop(sheet, '__new__'),
        ),
        ...state.playlists.map((playlist) => ListTile(
          leading: const Icon(Icons.queue_music),
          title: Text(playlist.name),
          subtitle: Text('${playlist.items.length} elementos'),
          onTap: () => Navigator.pop(sheet, playlist.id),
        )),
      ],
    )),
  );
  if (!context.mounted || selectedList == null) return false;
  Playlist? target;
  if (selectedList == '__new__') {
    target = await _createPlaylist(context, state);
  } else {
    for (final playlist in state.playlists) {
      if (playlist.id == selectedList) target = playlist;
    }
  }
  if (!context.mounted || target == null) return false;
  final added = state.addPlaylistItems(
    target.id,
    episodes.map((episode) => PlaylistItem(episodeId: episode.id)),
  );
  ScaffoldMessenger.of(context).hideCurrentSnackBar();
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text('${added} episodios añadidos a “${target.name}”.${added < episodes.length ? ' Los repetidos no se duplicaron.' : ''}'),
  ));
  return true;
}

Future<void> _playlistSheet(BuildContext context, AppState state, Episode episode, {int seconds = 0, String label = ''}) async {
  final item = PlaylistItem(episodeId: episode.id, seconds: seconds, label: label);
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheet) => StatefulBuilder(builder: (context, setModalState) {
      bool selected(Playlist playlist) => playlist.items.any((saved) => saved.episodeId == episode.id && saved.seconds == seconds);
      final selectedCount = state.playlists.where(selected).length;
      return SafeArea(child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .72),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: CircleAvatar(child: Icon(seconds > 0 || label.isNotEmpty ? Icons.segment : Icons.podcasts)),
            title: Text(seconds > 0 || label.isNotEmpty ? 'Guardar este fragmento' : 'Guardar este episodio'),
            subtitle: Text(seconds > 0 || label.isNotEmpty ? '${label.isEmpty ? episode.title : label} · ${clock(seconds)}' : episode.title, maxLines: 2, overflow: TextOverflow.ellipsis),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: FilledButton.tonalIcon(
              onPressed: () async {
                await _createPlaylist(context, state, initialItem: item);
                if (context.mounted) setModalState(() {});
              },
              icon: const Icon(Icons.add),
              label: const Text('Crear una lista y añadirlo'),
            ),
          ),
          const Divider(height: 24),
          if (state.playlists.isEmpty)
            const Padding(padding: EdgeInsets.fromLTRB(20, 4, 20, 20), child: Text('Todavía no tienes listas. Puedes crear una sin salir de esta ventana.', textAlign: TextAlign.center))
          else
            Flexible(child: ListView(
              shrinkWrap: true,
              children: state.playlists.map((playlist) => CheckboxListTile(
                secondary: const Icon(Icons.queue_music),
                title: Text(playlist.name),
                subtitle: Text('${playlist.items.length} elementos'),
                value: selected(playlist),
                onChanged: (_) {
                  state.togglePlaylist(playlist.id, episode.id, seconds: seconds, label: label);
                  setModalState(() {});
                },
              )).toList(),
            )),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Row(children: [
              Expanded(child: Text(selectedCount == 0 ? 'No está en ninguna lista' : 'Añadido a $selectedCount ${selectedCount == 1 ? 'lista' : 'listas'}')),
              FilledButton(onPressed: () => Navigator.pop(sheet), child: const Text('Listo')),
            ]),
          ),
        ]),
      ));
    }),
  );
}

Future<void> _createSearchPlaylist(BuildContext context, AppState state, List<_SearchPartHit> results, String query) async {
  final title = TextEditingController(text: query.isEmpty ? 'Resultados de búsqueda' : 'Buscar: $query');
  await showDialog(context: context, builder: (dialog) => AlertDialog(title: const Text('Lista desde resultados'), content: TextField(controller: title, autofocus: true, decoration: const InputDecoration(labelText: 'Nombre de la lista')), actions: [TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Cancelar')), FilledButton(onPressed: () { final items = results.map((hit) => PlaylistItem(episodeId: hit.episode.id, seconds: hit.topic.seconds, label: hit.topic.title)).toList(); state.createPlaylistFromSearch(title.text.trim().isEmpty ? 'Resultados de búsqueda' : title.text.trim(), items); Navigator.pop(dialog); }, child: const Text('Crear'))]));
}

void _removePlaylistItemWithUndo(BuildContext context, AppState state, Playlist playlist, PlaylistItem item, int index) {
  state.removePlaylistItem(playlist.id, item);
  ScaffoldMessenger.of(context).clearSnackBars();
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: const Text('Eliminado de la lista.'),
    action: SnackBarAction(label: 'Deshacer', onPressed: () => state.addPlaylistItem(playlist.id, item, index: index)),
  ));
}

Future<void> _confirmDeletePlaylist(BuildContext context, AppState state, Playlist playlist) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: const Text('Eliminar lista'),
      content: Text('¿Quieres eliminar “${playlist.name}”? Los episodios y fragmentos no se borrarán del catálogo.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('Cancelar')),
        FilledButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('Eliminar')),
      ],
    ),
  );
  if (confirmed == true) state.deletePlaylist(playlist.id);
}

void _showEpisodeTopics(BuildContext context, Episode episode) {
  final state = context.read<AppState>();
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheet) => DraggableScrollableSheet(
      initialChildSize: .68,
      minChildSize: .4,
      maxChildSize: .92,
      expand: false,
      builder: (context, controller) => Column(children: [
        ListTile(
          title: Text('Ep. ${episode.number}${episode.part}', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
          subtitle: Text([episode.title, if (episode.published != null) DateFormat('dd/MM/yyyy').format(episode.published!), clock(episode.durationSeconds)].join('\n')),
          trailing: IconButton(tooltip: 'Añadir episodio a una lista', icon: const Icon(Icons.playlist_add), onPressed: () => _playlistSheet(context, state, episode)),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: SizedBox(width: double.infinity, child: FilledButton.icon(
            onPressed: () { Navigator.pop(sheet); context.read<AudioController>().play(episode); },
            icon: const Icon(Icons.play_arrow),
            label: const Text('Reproducir episodio'),
          )),
        ),
        const Padding(padding: EdgeInsets.fromLTRB(16, 18, 16, 6), child: Align(alignment: Alignment.centerLeft, child: Text('Partes y temas', style: TextStyle(fontWeight: FontWeight.bold)))),
        Expanded(child: episode.topics.isEmpty
          ? const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('Este episodio todavía no tiene partes minutadas.')))
          : ListView.builder(
              controller: controller,
              itemCount: episode.topics.length,
              itemBuilder: (_, index) {
                final topic = episode.topics[index];
                return ListTile(
                  leading: CircleAvatar(child: Text(clock(topic.seconds), style: const TextStyle(fontSize: 10))),
                  title: Text(topic.title),
                  subtitle: const Text('Toca para reproducir desde este tema'),
                  trailing: IconButton(tooltip: 'Añadir fragmento a listas', icon: const Icon(Icons.add_circle_outline), onPressed: () => _playlistSheet(context, state, episode, seconds: topic.seconds, label: topic.title)),
                  onTap: () { Navigator.pop(sheet); context.read<AudioController>().playTopic(episode, topic); },
                );
              },
            )),
      ]),
    ),
  );
}

void _showPodcastInfo(BuildContext context, AppState state) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (_) => DraggableScrollableSheet(
      initialChildSize: .72,
      minChildSize: .4,
      maxChildSize: .94,
      expand: false,
      builder: (_, controller) => FutureBuilder<PodcastInfo>(
        future: state.repository.loadInfo(),
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          if (snapshot.hasError) return const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('No se pudo cargar la información. Se mostrará cuando el JSON esté publicado o exista caché.')));
          final info = snapshot.data!;
          return ListView(
            controller: controller,
            padding: const EdgeInsets.all(20),
            children: [
              Text(info.name, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              Text([info.genre, info.language, info.country].where((v) => v.isNotEmpty).join(' · ')),
              const SizedBox(height: 16),
              Text(info.description),
              const SectionTitle('Colaboradores'),
              ...info.collaborators.map((c) => ExpansionTile(title: Text(c.name), subtitle: Text(c.role), children: [Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), child: Text(c.info))])),
              if (info.website.isNotEmpty) TextButton.icon(onPressed: () => launchUrl(Uri.parse(info.website)), icon: const Icon(Icons.open_in_new), label: const Text('Sitio web')),
              const Padding(padding: EdgeInsets.symmetric(vertical: 20), child: Divider()),
              Text('Desarrollado por Angel Soto', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              const Text('Soy un veterinario clínico de pequeños animales, apasionado por la ciencia en general y la física en particular, que ha querido agradecer a todo el equipo de Señal y Ruido todos estos años de enseñanza con esta aplicación. Con toda mi admiración hacia todos los integrantes del programa.'),
              const SizedBox(height: 12),
              const Text('Angel Soto (septiembre de 2026)', style: TextStyle(fontStyle: FontStyle.italic)),
            ],
          );
        },
      ),
    ),
  );
}
