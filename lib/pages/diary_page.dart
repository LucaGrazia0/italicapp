import 'package:flutter/material.dart';
import '../app_store.dart';
import '../models/observation.dart';
import '../widgets/photo_view.dart';
import 'observation_page.dart';
import '../theme/app_theme.dart';
import '../widgets/diary_achievements.dart';
import 'plot_page.dart';
import '../widgets/diary_filters.dart';
import 'dataset_export_page.dart';
import '../services/diary_filter.dart';
import '../data/italic_reference_repository.dart';
import 'species_picker_page.dart';

class DiaryPage extends StatefulWidget {
  const DiaryPage({super.key, required this.store, this.loadTaxa});
  final AppStore store;
  final Future<List<ItalicTaxon>> Function()? loadTaxa;

  @override
  State<DiaryPage> createState() => _DiaryPageState();
}

class _DiaryPageState extends State<DiaryPage> {
  bool plotsMode = false;
  final choosingSpecies = <String>{};

  Future<void> chooseSpecies(Observation observation) async {
    if (choosingSpecies.contains(observation.id)) return;
    setState(() => choosingSpecies.add(observation.id));
    try {
      await chooseObservationSpecies(
        context,
        store: widget.store,
        observation: observation,
        loadTaxa: widget.loadTaxa,
      );
    } finally {
      if (mounted) setState(() => choosingSpecies.remove(observation.id));
    }
  }

  @override
  void initState() {
    super.initState();
    widget.store.addListener(refresh);
  }

  @override
  void dispose() {
    widget.store.removeListener(refresh);
    super.dispose();
  }

  void refresh() => setState(() {});

  @override
  Widget build(BuildContext context) {
    if (widget.store.loading) {
      return const Center(child: CircularProgressIndicator());
    }
    final groups = <DateTime, List<Observation>>{};
    for (final o in widget.store.filteredObservations.where(
      (o) => o.plotId == null || widget.store.plotById(o.plotId!) == null,
    )) {
      final d = DateTime(o.eventDate.year, o.eventDate.month, o.eventDate.day);
      groups.putIfAbsent(d, () => []).add(o);
    }
    final days = groups.keys.toList()..sort((a, b) => b.compareTo(a));

    return CustomScrollView(
      key: const PageStorageKey('diary-scroll'),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Diario',
                        style: Theme.of(context).textTheme.headlineMedium
                            ?.copyWith(
                              color: AppTheme.forest,
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                    ),
                    DiaryAchievements(store: widget.store),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [AppTheme.forest, Color(0xFF3D6A50)],
                    ),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.spa_outlined,
                        size: 34,
                        color: Color(0xFFD8E9BB),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Le tue esplorazioni',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${widget.store.observations.length} ritrovamenti · ${widget.store.plots.length} plot',
                              style: const TextStyle(
                                color: Colors.white,
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                SegmentedButton<bool>(
                  key: const ValueKey('diary-sections'),
                  segments: const [
                    ButtonSegment(
                      value: false,
                      label: Text('Ritrovamenti'),
                      icon: Icon(Icons.photo_library_outlined),
                    ),
                    ButtonSegment(
                      value: true,
                      label: Text('Plot'),
                      icon: Icon(Icons.grid_view_rounded),
                    ),
                  ],
                  selected: {plotsMode},
                  onSelectionChanged: (value) =>
                      setState(() => plotsMode = value.single),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    DiaryFilters(store: widget.store, compact: true),
                    const SizedBox(width: 10),
                    IconButton.filledTonal(
                      key: const ValueKey('export-diary'),
                      tooltip: 'Esporta / condividi',
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              DatasetExportPage(store: widget.store),
                        ),
                      ),
                      icon: const Icon(Icons.ios_share),
                    ),
                    if (widget.store.diaryFilter.active) ...[
                      const SizedBox(width: 10),
                      IconButton(
                        tooltip: 'Azzera filtri',
                        onPressed: () =>
                            widget.store.setDiaryFilter(const DiaryFilter()),
                        icon: const Icon(Icons.filter_alt_off_outlined),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 12),
                if (widget.store.plotPhotoRecoveryNotice != null)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(widget.store.plotPhotoRecoveryNotice!),
                    ),
                  ),
                if (plotsMode) PlotListSection(store: widget.store),
                if (!plotsMode && days.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(28),
                      child: Column(
                        children: [
                          Icon(Icons.eco_outlined, size: 52),
                          SizedBox(height: 12),
                          Text('Nessuna osservazione'),
                          SizedBox(height: 5),
                          Text(
                            'Apri Fotocamera per creare la prima osservazione.',
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (!plotsMode)
          for (final day in days) ...[
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              sliver: SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: 12, bottom: 8),
                  child: Text(
                    dayLabel(day),
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              sliver: SliverGrid.builder(
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 250,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: .8,
                ),
                itemCount: groups[day]!.length,
                itemBuilder: (_, i) {
                  final o = groups[day]![i];
                  return Card(
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          settings: RouteSettings(
                            name: ObservationPage.routeName(o.id),
                          ),
                          builder: (_) => ObservationPage(
                            observation: o,
                            store: widget.store,
                          ),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: ObservationPhoto(o)),
                          Padding(
                            padding: const EdgeInsets.all(10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${two(o.createdAt.hour)}:${two(o.createdAt.minute)}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                TextButton(
                                  key: ValueKey('diary-choose-species-${o.id}'),
                                  style: TextButton.styleFrom(
                                    padding: EdgeInsets.zero,
                                    minimumSize: const Size(0, 44),
                                    alignment: Alignment.centerLeft,
                                  ),
                                  onPressed: choosingSpecies.contains(o.id)
                                      ? null
                                      : () => chooseSpecies(o),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          o.displayTaxonName ?? 'Scegli genere o specie',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      const Icon(
                                        Icons.arrow_drop_down,
                                        size: 20,
                                      ),
                                    ],
                                  ),
                                ),
                                if (o.taxonName != null)
                                  Text(o.identificationRankLabel, style: Theme.of(context).textTheme.bodySmall),
                                Text(
                                  o.positionLabel,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        const SliverToBoxAdapter(child: SizedBox(height: 20)),
      ],
    );
  }
}

String two(int n) => n.toString().padLeft(2, '0');
String dayLabel(DateTime d) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  if (d == today) return 'OGGI';
  return '${two(d.day)}/${two(d.month)}/${d.year}';
}
