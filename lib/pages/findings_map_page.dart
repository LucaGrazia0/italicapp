import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;
import '../widgets/map_tools.dart';
import '../app_store.dart';
import '../models/observation.dart';
import '../services/online_map.dart';
import '../theme/app_theme.dart';
import 'observation_page.dart';
import 'plot_page.dart';
import '../services/map_categories.dart';
import '../data/italic_reference_repository.dart';
import '../widgets/diary_filters.dart';
import '../data/scientific_data.dart';

class FindingsMapPage extends StatefulWidget {
  const FindingsMapPage({
    super.key,
    required this.store,
    this.tileProvider,
    this.onOpen,
  });
  final AppStore store;
  final TileProvider? tileProvider;
  final ValueChanged<Observation>? onOpen;
  @override
  State<FindingsMapPage> createState() => _FindingsMapPageState();
}

class _FindingsMapPageState extends State<FindingsMapPage> {
  final controller = MapController();
  final speciesSearch = TextEditingController();
  bool ready = false, failed = false, showFilters = true;
  int generation = 0;
  String query = '';
  MapBaseLayer layer = MapBaseLayer.street;
  FindingColorMode colorMode = FindingColorMode.identification;
  MapCategories categories = MapCategories([]);
  String? categoryError;
  Future<void> loadCategories() async {
    try {
      final repo = ItalicReferenceRepository();
      await repo.load();
      if (mounted) setState(() => categories = MapCategories(repo.taxa));
    } catch (_) {
      if (mounted) {
        setState(
          () => categoryError = 'Forme di crescita non disponibili. Riprova.',
        );
      }
    }
  }

  FindingCategory category(Observation o) => categories.category(
    o,
    colorMode,
    plotSubstrate: widget.store.plotById(o.plotId ?? '')?.substrate,
  );

  List<Observation> get records => widget.store.mapObservations
      .where(
        (o) =>
            query.isEmpty ||
            (o.taxonName ?? 'Non determinato').toLowerCase().contains(query) ||
            (widget.store
                    .plotById(o.plotId ?? '')
                    ?.name
                    .toLowerCase()
                    .contains(query) ??
                false),
      )
      .toList();
  LatLng point(Observation o) =>
      LatLng(o.latitude!.clamp(-85.05112878, 85.05112878), o.longitude!);
  void changed() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    widget.store.addListener(changed);
    loadCategories();
    ScientificData.changes.addListener(loadCategories);
  }

  @override
  void dispose() {
    widget.store.removeListener(changed);
    ScientificData.changes.removeListener(loadCategories);
    controller.dispose();
    speciesSearch.dispose();
    super.dispose();
  }

  void open(Observation o) {
    Observation? original;
    for (final observation in widget.store.observations) {
      if (observation.id == o.id) {
        original = observation;
        break;
      }
    }
    if (widget.onOpen != null) {
      widget.onOpen!(original ?? o);
      return;
    }
    if (original == null && o.plotId != null) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => PlotPage(store: widget.store, plotId: o.plotId!),
        ),
      );
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        settings: RouteSettings(
          name: ObservationPage.routeName(original?.id ?? o.id),
        ),
        builder: (_) =>
            ObservationPage(observation: original ?? o, store: widget.store),
      ),
    );
  }

  void showRecords(
    List<Observation> observations,
  ) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) => SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .65,
        child: ListView.builder(
          itemCount: observations.length,
          itemBuilder: (_, i) {
            final o = observations[i];
            return ListTile(
              key: ValueKey('map-record-${o.id}'),
              leading: Icon(
                o.hasPosition
                    ? Icons.location_on_outlined
                    : Icons.location_off_outlined,
                color: category(o).color,
              ),
              title: Text(o.taxonName ?? 'Non determinato'),
              subtitle: Text(
                o.hasPosition
                    ? '${o.latitude!.toStringAsFixed(5)}, ${o.longitude!.toStringAsFixed(5)} · ${o.createdAt.day}/${o.createdAt.month}/${o.createdAt.year}'
                    : 'Posizione da aggiungere dal diario',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.pop(sheet);
                open(o);
              },
            );
          },
        ),
      ),
    ),
  );
  void fit(List<Observation> observations) {
    if (!ready || observations.isEmpty) return;
    if (observations.length == 1) {
      controller.move(point(observations.first), 15);
      return;
    }
    controller.fitCamera(
      CameraFit.coordinates(
        coordinates: observations.map(point).toList(),
        padding: const EdgeInsets.all(48),
        maxZoom: 16,
      ),
    );
  }

  void tileFailed() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted && !failed) setState(() => failed = true);
  });

  @override
  Widget build(BuildContext context) {
    final all = records;
    final located = all.where((o) => o.hasPosition).toList();
    final missing = all.length - located.length;
    final groups = <String, List<Observation>>{};
    for (final o in located) {
      groups
          .putIfAbsent(
            '${o.latitude!.toStringAsFixed(6)},${o.longitude!.toStringAsFixed(6)}',
            () => [],
          )
          .add(o);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'I tuoi ritrovamenti',
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: AppTheme.forest,
                          ),
                    ),
                  ),
                  IconButton.filledTonal(
                    key: const ValueKey('findings-toggle-controls'),
                    tooltip: showFilters
                        ? 'Nascondi i controlli della mappa'
                        : 'Mostra i controlli della mappa',
                    onPressed: () {
                      FocusManager.instance.primaryFocus?.unfocus();
                      setState(() => showFilters = !showFilters);
                    },
                    icon: Icon(showFilters ? Icons.expand_less : Icons.tune),
                  ),
                ],
              ),
              if (showFilters)
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(context).height * .32,
                  ),
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 6),
                        Text(
                          '${located.length} ritrovamenti sulla mappa${missing > 0 ? ' · $missing senza posizione' : ''}',
                          key: const ValueKey('findings-count'),
                        ),
                        DiaryFilters(store: widget.store),
                        const SizedBox(height: 16),
                        DropdownButtonFormField<FindingColorMode>(
                          key: const ValueKey('map-color-mode'),
                          initialValue: colorMode,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Colora i segnalini per',
                            isDense: true,
                          ),
                          items: [
                            for (final mode in FindingColorMode.values)
                              DropdownMenuItem(
                                value: mode,
                                child: Text(mode.label),
                              ),
                          ],
                          onChanged: (v) {
                            if (v != null) setState(() => colorMode = v);
                          },
                        ),
                        const SizedBox(height: 6),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              for (final item in {
                                for (final o in located)
                                  category(o).label: category(o),
                              }.values)
                                Padding(
                                  padding: const EdgeInsets.only(right: 12),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.circle,
                                        size: 10,
                                        color: item.color,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        item.label,
                                        style: Theme.of(
                                          context,
                                        ).textTheme.bodySmall,
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (colorMode == FindingColorMode.growth &&
                            categoryError != null)
                          TextButton(
                            onPressed: loadCategories,
                            child: Text(categoryError!),
                          ),
                        const SizedBox(height: 8),
                        MapTools(
                          layer: layer,
                          onLayer: (v) => setState(() {
                            layer = v;
                            generation++;
                            failed = false;
                          }),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          key: const ValueKey('findings-search'),
                          decoration: const InputDecoration(
                            hintText: 'Cerca tra le specie trovate',
                            prefixIcon: Icon(Icons.search),
                            isDense: true,
                          ),
                          controller: speciesSearch,
                          onChanged: (value) => setState(
                            () => query = value.trim().toLowerCase(),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        ...[
          if (failed)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Mappa online non disponibile. I ritrovamenti restano consultabili nella lista.',
                      key: ValueKey('findings-map-offline'),
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() {
                      generation++;
                      failed = false;
                    }),
                    child: const Text('Riprova'),
                  ),
                ],
              ),
            ),
          Expanded(
            child: Stack(
              children: [
                FlutterMap(
                  mapController: controller,
                  options: MapOptions(
                    interactionOptions: northUpInteractions,
                    initialCenter: located.isEmpty
                        ? const LatLng(42.5, 12.5)
                        : point(located.first),
                    initialZoom: located.length == 1 ? 15 : 5,
                    initialCameraFit: located.length > 1
                        ? CameraFit.coordinates(
                            coordinates: located.map(point).toList(),
                            padding: const EdgeInsets.all(48),
                            maxZoom: 16,
                          )
                        : null,
                    onMapReady: () => ready = true,
                    minZoom: 2,
                    maxZoom: 19,
                  ),
                  children: [
                    TileLayer(
                      key: ValueKey('findings-tiles-$generation'),
                      urlTemplate: layer.template,
                      userAgentPackageName: 'it.italic.italicapp',
                      tileProvider: widget.tileProvider,
                      panBuffer: 0,
                      maxNativeZoom: 19,
                      errorTileCallback: (_, _, _) => tileFailed(),
                    ),
                    MarkerLayer(
                      markers: [
                        for (final group in groups.values)
                          Marker(
                            point: point(group.first),
                            width: 52,
                            height: 52,
                            alignment: Alignment.topCenter,
                            child: Semantics(
                              button: true,
                              label:
                                  '${group.length} ritrovamenti: ${group.map((o) => o.taxonName ?? 'Non determinato').join(', ')}',
                              child: InkWell(
                                key: ValueKey(
                                  'findings-marker-${group.first.id}',
                                ),
                                onTap: () => showRecords(group),
                                child: CustomPaint(
                                  painter: _GroupedPin([
                                    for (final o in group) category(o).color,
                                  ]),
                                  child: Center(
                                    child: Padding(
                                      padding: const EdgeInsets.only(bottom: 8),
                                      child: Text(
                                        '${group.length}',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
                Positioned(
                  left: 12,
                  right: 68,
                  top: 12,
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: MapPlaceSearchButton(
                      showLabel: true,
                      onPlace: (place) {
                        if (ready) focusPlace(controller, place);
                      },
                    ),
                  ),
                ),
                if (located.isNotEmpty)
                  Positioned(
                    right: 12,
                    top: 12,
                    child: FloatingActionButton.small(
                      heroTag: 'findings-fit',
                      tooltip: 'Mostra tutti i ritrovamenti',
                      onPressed: () => fit(located),
                      child: const Icon(Icons.center_focus_strong),
                    ),
                  ),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: MapCredits(layer: layer),
                ),
                if (all.isEmpty)
                  const Positioned(
                    left: 12,
                    top: 68,
                    right: 12,
                    child: Card(
                      child: Padding(
                        padding: EdgeInsets.all(12),
                        child: Text(
                          'Nessun ritrovamento corrisponde alla ricerca o ai filtri. Puoi comunque esplorare la mappa.',
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: FilledButton.icon(
              key: const ValueKey('findings-list'),
              onPressed: () => showRecords(all),
              icon: const Icon(Icons.list_alt),
              label: Text('Vedi i ritrovamenti (${all.length})'),
            ),
          ),
        ],
      ],
    );
  }
}

class _GroupedPin extends CustomPainter {
  _GroupedPin(this.colors);
  final List<Color> colors;
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * .38),
        radius = size.width * .37;
    canvas.drawPath(
      Path()
        ..moveTo(center.dx - radius * .55, center.dy + radius * .55)
        ..lineTo(center.dx, size.height * .96)
        ..lineTo(center.dx + radius * .55, center.dy + radius * .55)
        ..close(),
      Paint()..color = colors.first,
    );
    final counts = <Color, int>{};
    for (final color in colors) {
      counts[color] = (counts[color] ?? 0) + 1;
    }
    var start = -1.57079632679;
    for (final entry in counts.entries) {
      final sweep = 6.28318530718 * entry.value / colors.length;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        start,
        sweep,
        true,
        Paint()..color = entry.key,
      );
      start += sweep;
    }
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = Colors.white,
    );
    canvas.drawCircle(
      center,
      radius * .43,
      Paint()..color = Colors.black.withValues(alpha: .45),
    );
  }

  @override
  bool shouldRepaint(covariant _GroupedPin old) => true;
}
