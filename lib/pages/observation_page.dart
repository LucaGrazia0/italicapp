import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models/map_position.dart';

import 'package:flutter/services.dart';

import '../app_store.dart';
import '../models/observation.dart';
import '../widgets/photo_view.dart';
import 'determination_page.dart';
import 'observation_export_page.dart';
import 'inaturalist_share_page.dart';
import '../services/field_dataset.dart';
import '../services/inaturalist_auth.dart';
import '../services/inaturalist_upload.dart';
import 'map_location_page.dart';
import 'species_name_page.dart';
import '../services/field_location.dart';
import '../services/diary_navigation.dart';
import 'species_picker_page.dart';
import '../data/italic_reference_repository.dart';
import 'italic_taxon_page.dart';

class ObservationPage extends StatefulWidget {
  static String routeName(String id) => DiaryNavigation.observationRoute(id);
  const ObservationPage({
    super.key,
    required this.observation,
    required this.store,
    this.mapBuilder,
    this.locationCapture,
    this.imagePicker,
    this.referenceLoader,
  });
  final Observation observation;
  final AppStore store;
  final Widget Function(Observation)? mapBuilder;
  final Future<FieldFix> Function()? locationCapture;
  final ImagePicker? imagePicker;
  final Future<ItalicReferenceRepository> Function()? referenceLoader;

  @override
  State<ObservationPage> createState() => _ObservationPageState();
}

class _ObservationPageState extends State<ObservationPage> {
  late final TextEditingController notes;
  String? substrate;
  bool editing = false;
  bool addingPhotos = false;
  bool savingPosition = false;
  bool choosingSpecies = false;
  bool locating = false;
  int locationRequest = 0;
  String? positionError;
  late Observation observation;
  Map<String, Object?>? inatStatus;
  Future<void> refreshINaturalistStatus() async {
    final auth = INaturalistAuth.shared;
    if (!auth.configured) return;
    try {
      final uploader = INaturalistUploader(auth: auth);
      final status = await uploader.status(observation);
      await uploader.repository.close();
      uploader.client.close();
      if (mounted) setState(() => inatStatus = status);
    } catch (_) {
      if (mounted) setState(() => inatStatus = null);
    }
  }

  static const substrates = [
    'Roccia silicea',
    'Roccia calcarea',
    'Corteccia',
    'Legno',
    'Suolo',
    'Muschio',
    'Altro',
  ];

  @override
  void initState() {
    super.initState();
    observation = widget.observation;
    notes = TextEditingController(text: widget.observation.notes);
    substrate = widget.observation.substrate;
    refreshINaturalistStatus();
  }

  @override
  void dispose() {
    locationRequest++;
    if (locating) FieldLocation.cancel();
    notes.dispose();
    super.dispose();
  }

  Future<void> saveEdit() async {
    observation.notes = notes.text.trim();
    observation.substrate = substrate;
    await widget.store.save(observation);
    if (mounted) setState(() => editing = false);
  }

  Future<void> addPhotos({required bool camera}) async {
    if (addingPhotos || editing || savingPosition || choosingSpecies) return;
    setState(() => addingPhotos = true);
    try {
      final picker = widget.imagePicker ?? ImagePicker();
      final List<XFile> files;
      if (camera) {
        final file = await picker.pickImage(
          source: ImageSource.camera,
          maxWidth: 1800,
          imageQuality: 88,
          requestFullMetadata: false,
        );
        files = [if (file != null) file];
      } else {
        files = await picker.pickMultiImage(
          maxWidth: 1800,
          imageQuality: 88,
          requestFullMetadata: false,
        );
      }
      if (!mounted || files.isEmpty) return;
      final photos = <ObservationPhotoData>[];
      for (final file in files) {
        final bytes = await file.readAsBytes();
        if (bytes.isNotEmpty) {
          final extension = switch (file.mimeType) {
            'image/png' => 'png',
            'image/jpeg' => 'jpg',
            'image/webp' => 'webp',
            'image/heic' => 'heic',
            'image/heif' => 'heif',
            _ => null,
          };
          final name = file.name.isNotEmpty
              ? file.name
              : (extension == null ? null : 'foto.$extension');
          photos.add(ObservationPhotoData(bytes, name));
        }
      }
      if (!mounted || photos.isEmpty) return;
      final updated = observation.copy();
      if (updated.photoBytes?.isNotEmpty != true) {
        final first = photos.removeAt(0);
        updated
          ..photoBytes = first.bytes
          ..photoName = first.name;
      }
      updated.additionalPhotos = List.unmodifiable([
        ...updated.additionalPhotos,
        ...photos,
      ]);
      await widget.store.save(updated);
      if (mounted) setState(() => observation = updated);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Impossibile aggiungere le foto. Riprova.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => addingPhotos = false);
    }
  }

  void openPhotos(int index) => Navigator.push(
    context,
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => ObservationPhotoGallery(
        photos: observation.photos,
        initialIndex: index,
      ),
    ),
  );

  Future<void> chooseSpecies() async {
    if (editing || savingPosition || choosingSpecies || addingPhotos) return;
    setState(() => choosingSpecies = true);
    try {
      final updated = await chooseObservationSpecies(
        context,
        store: widget.store,
        observation: observation,
      );
      if (updated != null && mounted) setState(() => observation = updated);
    } finally {
      if (mounted) setState(() => choosingSpecies = false);
    }
  }

  Future<ItalicReferenceRepository> _loadReference() async {
    final repo = ItalicReferenceRepository();
    await repo.load();
    return repo;
  }

  Future<void> openTaxon() async {
    final current = observation;
    try {
      final repo = widget.referenceLoader != null
          ? await widget.referenceLoader!()
          : await _loadReference();
      if (!mounted) return;
      if (current.rank == IdentificationRank.genus &&
          current.taxonGenusId != null) {
        final genus = repo.genusById(current.taxonGenusId!);
        if (genus != null) {
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => ItalicGenusPage(genus: genus, taxa: repo.taxa),
            ),
          );
          return;
        }
      } else if (current.rank == IdentificationRank.species &&
          current.taxonItalicId != null) {
        final taxon = repo.byId(current.taxonItalicId!);
        if (taxon != null) {
          await Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => ItalicTaxonPage(taxon: taxon)),
          );
          return;
        }
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Scheda non disponibile per questo identificativo. Seleziona un taxon dalla checklist.',
          ),
        ),
      );
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Catalogo ITALIC non disponibile.')),
        );
    }
  }

  Future<void> choosePosition() async {
    if (savingPosition || editing || addingPhotos) return;
    final point = await Navigator.push<MapPosition>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            widget.mapBuilder?.call(observation) ??
            MapLocationPage(
              initialLatitude: observation.hasPosition
                  ? observation.latitude
                  : null,
              initialLongitude: observation.hasPosition
                  ? observation.longitude
                  : null,
              initialUncertaintyInMeters:
                  observation.coordinateUncertaintyInMeters,
            ),
      ),
    );
    if (!mounted || point == null) return;
    setState(() {
      savingPosition = true;
      positionError = null;
    });
    try {
      final updated = observation.withMapPosition(
        point.latitude,
        point.longitude,
        uncertaintyInMeters: point.uncertaintyInMeters,
        terrainAltitude: point.terrainAltitude,
        terrainSource: point.altitudeReference,
      );
      await widget.store.save(updated);
      if (!mounted) return;
      setState(() => observation = updated);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Posizione salvata nel diario. Disponibile anche offline.',
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Impossibile salvare la posizione. Il punto precedente è stato conservato. Riprova.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => savingPosition = false);
    }
  }

  Future<void> locate() async {
    if (savingPosition || editing || addingPhotos) return;
    final request = ++locationRequest;
    setState(() {
      savingPosition = true;
      locating = true;
      positionError = null;
    });
    try {
      final fix = await (widget.locationCapture ?? FieldLocation.capture)();
      if (!mounted || request != locationRequest) return;
      setState(() => locating = false);
      final updated = fix.applyTo(observation);
      await widget.store.save(updated);
      if (!mounted || request != locationRequest) return;
      setState(() => observation = updated);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Posizione GPS salvata nel diario.')),
      );
    } catch (e) {
      if (!mounted || request != locationRequest) return;
      setState(
        () => positionError = e is PlatformException
            ? '${e.message ?? "Misura GPS non disponibile."} Il punto precedente è stato conservato.'
            : 'Posizione GPS non salvata. Il punto precedente è stato conservato. $e',
      );
    } finally {
      if (mounted && request == locationRequest) {
        setState(() {
          savingPosition = false;
          locating = false;
        });
      }
    }
  }

  Future<void> cancelLocate() async {
    locationRequest++;
    setState(() {
      savingPosition = false;
      locating = false;
    });
    await FieldLocation.cancel();
  }

  Future<void> remove() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Eliminare osservazione?'),
        content: const Text(
          'Foto e dati locali di questa osservazione verranno eliminati.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Annulla'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Elimina'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await widget.store.delete(observation);
      if (mounted) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = observation;
    final photos = o.photos;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Osservazione'),
        actions: [
          IconButton(
            tooltip: editing
                ? 'Salva le modifiche prima di condividere'
                : 'Condividi risultati',
            onPressed: editing || savingPosition || addingPhotos
                ? null
                : () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ObservationExportPage(observations: [o]),
                    ),
                  ),
            icon: const Icon(Icons.ios_share),
          ),
          IconButton(
            tooltip: editing ? 'Salva' : 'Modifica',
            onPressed: savingPosition || addingPhotos
                ? null
                : editing
                ? saveEdit
                : () => setState(() => editing = true),
            icon: Icon(editing ? Icons.save : Icons.edit_outlined),
          ),
          IconButton(
            tooltip: 'Elimina',
            onPressed: savingPosition || addingPhotos ? null : remove,
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              if (o.plotId != null && widget.store.plotById(o.plotId!) != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    'Plot · ${widget.store.plotById(o.plotId!)!.name}${!o.hasPosition && widget.store.plotById(o.plotId!)!.hasPosition ? ' · posizione disponibile nel plot' : ''}',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
              AspectRatio(
                aspectRatio: 16 / 10,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(22),
                  child: photos.isEmpty
                      ? ObservationPhoto(o)
                      : Stack(
                          fit: StackFit.expand,
                          children: [
                            ObservationPhoto(o),
                            Positioned(
                              bottom: 8,
                              right: 8,
                              child: IconButton.filled(
                                tooltip: 'Ingrandisci foto',
                                onPressed: () => openPhotos(0),
                                icon: const Icon(Icons.zoom_in),
                              ),
                            ),
                            Positioned.fill(
                              child: Padding(
                                padding: const EdgeInsets.only(bottom: 58),
                                child: Material(
                                  color: Colors.transparent,
                                  child: InkWell(onTap: () => openPhotos(0)),
                                ),
                              ),
                            ),
                          ],
                        ),
                ),
              ),
              if (photos.length > 1)
                SizedBox(
                  height: 74,
                  child: ListView.separated(
                    padding: const EdgeInsets.only(top: 8),
                    scrollDirection: Axis.horizontal,
                    itemCount: photos.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (_, index) => Semantics(
                      button: true,
                      label: 'Apri foto ${index + 1}',
                      child: GestureDetector(
                        onTap: () => openPhotos(index),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(9),
                          child: Image.memory(
                            photos[index].bytes,
                            width: 76,
                            height: 66,
                            cacheWidth: 224,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              Align(
                alignment: Alignment.centerLeft,
                child: PopupMenuButton<bool>(
                  enabled:
                      !addingPhotos &&
                      !editing &&
                      !savingPosition &&
                      !choosingSpecies,
                  onSelected: (camera) => addPhotos(camera: camera),
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: false,
                      child: Text('Scegli dalla galleria'),
                    ),
                    PopupMenuItem(value: true, child: Text('Scatta una foto')),
                  ],
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 12,
                      horizontal: 8,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.add_photo_alternate_outlined),
                        const SizedBox(width: 8),
                        Text(
                          addingPhotos ? 'Salvataggio foto…' : 'Aggiungi foto',
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: ListTile(
                  key: const ValueKey('choose-observation-species'),
                  leading: const Icon(Icons.eco_outlined),
                  title: Text(o.displayTaxonName ?? 'Scegli genere o specie'),
                  subtitle:
                      o.identificationPath == null &&
                          (o.rank == IdentificationRank.species ||
                              o.rank == IdentificationRank.genus ||
                              o.taxonName == null)
                      ? null
                      : Text(
                          [
                            o.identificationRankLabel,
                            if (o.identificationPath != null)
                              o.identificationMethod == 'manual'
                                  ? 'Nome scelto · percorso salvato'
                                  : '${o.identificationPath!.answerCount} risposte salvate',
                          ].join(' · '),
                        ),
                  trailing: const Icon(Icons.arrow_drop_down),
                  onTap:
                      editing ||
                          savingPosition ||
                          choosingSpecies ||
                          addingPhotos
                      ? null
                      : chooseSpecies,
                ),
              ),
              if (o.rank == IdentificationRank.genus ||
                  o.rank == IdentificationRank.species)
                OutlinedButton.icon(
                  key: const ValueKey('open-observation-taxon'),
                  onPressed: openTaxon,
                  icon: const Icon(Icons.menu_book_outlined),
                  label: Text(
                    o.rank == IdentificationRank.genus
                        ? 'Vai alla scheda del genere'
                        : 'Vai alla scheda della specie',
                  ),
                ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      key: const ValueKey('identify-observation'),
                      onPressed: editing || savingPosition || addingPhotos
                          ? null
                          : () => _openDetermination(context),
                      icon: const Icon(Icons.account_tree_outlined),
                      label: const Text(
                        'Usa chiave',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const ValueKey('write-observation-species'),
                      onPressed: editing || savingPosition || addingPhotos
                          ? null
                          : () async {
                              final updated = await Navigator.push<Observation>(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => SpeciesNamePage(
                                    store: widget.store,
                                    observation: observation,
                                  ),
                                ),
                              );
                              if (updated != null && mounted) {
                                setState(() => observation = updated);
                              }
                            },
                      icon: const Icon(Icons.edit_note),
                      label: const Text(
                        'Scrivi nome',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 22),
              const SizedBox(height: 18),
              Text(
                '${date(o.createdAt)} • ${two(o.createdAt.hour)}:${two(o.createdAt.minute)}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const Divider(height: 30),
              info(
                Icons.location_on_outlined,
                'Coordinate',
                o.hasPosition
                    ? '${o.latitude!.toStringAsFixed(6)}, ${o.longitude!.toStringAsFixed(6)}'
                    : 'Da aggiungere · puoi scegliere il punto sulla mappa online',
              ),
              if (o.hasPosition)
                info(
                  o.isMapPosition ? Icons.touch_app_outlined : Icons.gps_fixed,
                  o.isMapPosition
                      ? 'Origine della posizione'
                      : 'Accuratezza GPS',
                  o.positionLabel,
                ),
              if (o.hasPosition && o.coordinateUncertaintyInMeters != null)
                info(
                  Icons.radio_button_unchecked,
                  'Incertezza stimata manualmente',
                  '${o.positionUncertaintyInMeters?.toStringAsFixed(1) ?? "—"} m di raggio',
                ),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      key: const ValueKey('observation-gps'),
                      onPressed: editing || savingPosition || addingPhotos
                          ? null
                          : locate,
                      icon: const Icon(Icons.gps_fixed),
                      label: const Text('Usa GPS'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const ValueKey('choose-map-position'),
                      onPressed: editing || savingPosition || addingPhotos
                          ? null
                          : choosePosition,
                      icon: const Icon(Icons.add_location_alt_outlined),
                      label: Text(
                        savingPosition
                            ? 'Salvataggio…'
                            : o.hasPosition
                            ? 'Modifica mappa'
                            : 'Scegli mappa',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'Il GPS registra dove ti trovi adesso. Sulla mappa online scegli il luogo del ritrovamento.',
              ),
              if (locating) ...[
                const LinearProgressIndicator(),
                const Text('Ricerca satelliti… fino a 35 secondi'),
                TextButton(
                  onPressed: cancelLocate,
                  child: const Text('Annulla misura GPS'),
                ),
              ],
              if (positionError != null)
                Text(
                  positionError!,
                  key: const ValueKey('observation-location-error'),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              Text(
                o.isMapPosition
                    ? 'Punto scelto manualmente. La quota, se disponibile, è stimata dal modello del terreno.'
                    : o.hasPosition
                    ? 'La correzione manuale sostituisce le coordinate e rimuove quota e precisione della misura GPS precedente.'
                    : 'Puoi aggiungere la posizione anche dopo il salvataggio della foto.',
              ),
              info(
                Icons.landscape_outlined,
                'Quota sul livello del mare',
                o.seaLevelAltitude == null
                    ? 'Non disponibile · il rilievo non contiene una quota s.l.m. verificabile'
                    : '${o.seaLevelAltitude!.toStringAsFixed(1)} m s.l.m.${o.isMapPosition ? " · stima del terreno" : ""}',
              ),
              info(
                Icons.height,
                'Accuratezza quota s.l.m.',
                o.seaLevelAccuracy == null
                    ? 'Non disponibile'
                    : '±${o.seaLevelAccuracy!.toStringAsFixed(1)} m',
              ),
              if (o.altitudeReference != null)
                info(
                  Icons.source_outlined,
                  'Fonte della quota',
                  o.altitudeReference!,
                ),
              if (o.gpsAltitude != null)
                info(
                  Icons.satellite_alt_outlined,
                  o.altitudeReference == null
                      ? 'Quota GPS originale · riferimento non dichiarato'
                      : 'Quota ellissoidica originale',
                  '${o.gpsAltitude!.toStringAsFixed(1)} m',
                ),
              if (o.positionMeasuredAt != null)
                info(
                  Icons.access_time,
                  o.isMapPosition
                      ? 'Punto scelto il'
                      : 'Misura della posizione',
                  o.positionMeasuredAt!.toLocal().toString(),
                ),
              if (o.satellitesUsed != null)
                info(
                  Icons.satellite_alt,
                  'Satelliti usati',
                  '${o.satellitesUsed}',
                ),
              if (o.positionMocked == true)
                const Text('Posizione simulata dal dispositivo.'),
              const SizedBox(height: 12),
              if (editing)
                DropdownButtonFormField<String>(
                  initialValue: substrate,
                  decoration: const InputDecoration(
                    labelText: 'Substrato',
                    border: OutlineInputBorder(),
                  ),
                  items: substrates
                      .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                      .toList(),
                  onChanged: (v) => setState(() => substrate = v),
                )
              else
                info(
                  Icons.layers_outlined,
                  'Substrato',
                  o.substrate ?? 'Non indicato',
                ),
              const SizedBox(height: 12),
              if (editing)
                TextField(
                  controller: notes,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'Note di campo',
                    border: OutlineInputBorder(),
                  ),
                )
              else
                info(
                  Icons.notes_outlined,
                  'Note',
                  o.notes.isEmpty ? 'Nessuna nota' : o.notes,
                ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                key: const ValueKey('observation-inaturalist'),
                onPressed: editing || savingPosition || addingPhotos
                    ? null
                    : () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => INaturalistSharePage(
                              observations: [o],
                              dataset: FieldDataset(
                                observations: [o],
                                plots: widget.store.plots,
                                regions: widget.store.regions,
                              ),
                            ),
                          ),
                        );
                        if (mounted) refreshINaturalistStatus();
                      },
                icon: const Icon(Icons.cloud_upload_outlined),
                label: Text(
                  inatStatus?['complete'] == true
                      ? 'Pubblicata su iNaturalist · ${inatStatus!['remoteId']}'
                      : inatStatus != null
                      ? 'Invio iNaturalist incompleto'
                      : 'Invia a iNaturalist',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openDetermination(BuildContext context) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DeterminationStartPage(
          observation: observation,
          store: widget.store,
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  Widget info(IconData icon, String title, String value) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Icon(icon),
    title: Text(title),
    subtitle: Text(value),
  );
}

String two(int n) => n.toString().padLeft(2, '0');
String date(DateTime d) => '${two(d.day)}/${two(d.month)}/${d.year}';
