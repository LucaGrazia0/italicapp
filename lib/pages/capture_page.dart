import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import '../models/map_position.dart';
import '../app_store.dart';
import '../models/observation.dart';
import '../services/field_location.dart';
import '../services/map_uncertainty.dart';
import 'package:flutter/services.dart';
import 'map_location_page.dart';
import 'species_picker_page.dart';
import '../data/italic_reference_repository.dart';
import '../services/manual_species.dart';

class CapturePage extends StatefulWidget {
  const CapturePage({
    super.key,
    required this.store,
    required this.onSaved,
    this.picker,
    this.mapBuilder,
    this.locationCapture,
    this.loadTaxa,
  });
  final AppStore store;
  final VoidCallback onSaved;
  final ImagePicker? picker;
  final Widget Function(double?, double?)? mapBuilder;
  final Future<FieldFix> Function()? locationCapture;
  final Future<List<ItalicTaxon>> Function()? loadTaxa;

  @override
  State<CapturePage> createState() => _CapturePageState();
}

class _CapturePageState extends State<CapturePage> {
  late final picker = widget.picker ?? ImagePicker();
  final notes = TextEditingController();
  Uint8List? photo;
  String? photoName;
  final additionalPhotos = <ObservationPhotoData>[];
  ItalicTaxon? species;
  FieldFix? position;
  MapPosition? mapPoint;
  DateTime? mapSelectedAt;
  int locationRequest = 0;
  bool locating = false;
  String? substrate;
  bool busy = false;
  String? error;

  final substrates = const [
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
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      _recoverPhoto();
    }
  }

  Future<void> _loadPhoto(XFile file) async {
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) throw StateError('Il file selezionato è vuoto.');
    if (!mounted) return;
    setState(() {
      photo = bytes;
      photoName = file.name;
      species = null;
    });
  }

  Future<void> _recoverPhoto() async {
    setState(() => busy = true);
    try {
      final response = await picker.retrieveLostData();
      if (response.isEmpty || !mounted) return;
      final files = response.files;
      if (files != null && files.isNotEmpty) {
        await _loadPhoto(files.first);
        await _appendFiles(files.skip(1).toList());
      } else if (response.exception != null) {
        setState(
          () => error =
              'Non è stato possibile recuperare la foto. Selezionala di nuovo dalla galleria.',
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'Recupero foto non disponibile. Puoi selezionare nuovamente la foto.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> pickPhoto(ImageSource source) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final x = await picker.pickImage(
        source: source,
        maxWidth: 1800,
        imageQuality: 88,
        requestFullMetadata: false,
      );
      if (x != null) {
        await _loadPhoto(x);
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => error =
              'Impossibile caricare la foto. Riprova e verifica i permessi per ${source == ImageSource.gallery ? "le foto" : "la fotocamera"}.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _appendFiles(List<XFile> files) async {
    final loaded = <ObservationPhotoData>[];
    for (final file in files) {
      final bytes = await file.readAsBytes();
      if (bytes.isNotEmpty) loaded.add(ObservationPhotoData(bytes, file.name));
    }
    if (!mounted || loaded.isEmpty) return;
    setState(() {
      if (photo == null) {
        final first = loaded.removeAt(0);
        photo = first.bytes;
        photoName = first.name;
      }
      additionalPhotos.addAll(loaded);
    });
  }

  Future<void> addPhotos(bool camera) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (camera) {
        final file = await picker.pickImage(
          source: ImageSource.camera,
          maxWidth: 1800,
          imageQuality: 88,
          requestFullMetadata: false,
        );
        if (file != null) await _appendFiles([file]);
      } else {
        await _appendFiles(
          await picker.pickMultiImage(
            maxWidth: 1800,
            imageQuality: 88,
            requestFullMetadata: false,
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'Impossibile aggiungere le foto. Le foto già scelte sono state conservate.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> locate() async {
    if (busy) return;
    final request = ++locationRequest;
    setState(() {
      busy = true;
      locating = true;
      error = null;
    });
    try {
      final fix = await (widget.locationCapture ?? FieldLocation.capture)();
      if (mounted && request == locationRequest) {
        setState(() {
          position = fix;
          mapPoint = null;
          mapSelectedAt = null;
        });
      }
    } catch (e) {
      if (mounted && request == locationRequest) {
        setState(
          () => error = e is PlatformException
              ? (e.message ?? 'Misura GPS non disponibile.')
              : 'Posizione non disponibile: $e',
        );
      }
    } finally {
      if (mounted && request == locationRequest) {
        setState(() {
          busy = false;
          locating = false;
        });
      }
    }
  }

  Future<void> cancelLocate() async {
    locationRequest++;
    setState(() {
      busy = false;
      locating = false;
    });
    await FieldLocation.cancel();
  }

  Future<void> chooseMap() async {
    if (busy) return;
    final lat = mapPoint?.latitude ?? position?.latitude;
    final lon = mapPoint?.longitude ?? position?.longitude;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final point = await Navigator.push<MapPosition>(
        context,
        MaterialPageRoute(
          builder: (_) =>
              widget.mapBuilder?.call(lat, lon) ??
              MapLocationPage(
                initialLatitude: lat,
                initialLongitude: lon,
                initialUncertaintyInMeters: mapPoint?.uncertaintyInMeters,
              ),
        ),
      );
      if (mounted && point != null) {
        setState(() {
          mapPoint = point;
          mapSelectedAt = DateTime.now();
          position = null;
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> save() async {
    if (photo == null) {
      setState(() => error = 'Aggiungi una foto per salvare l’osservazione.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    final now = DateTime.now();
    final base = Observation(
      id: 'obs-${now.microsecondsSinceEpoch}',
      createdAt: now,
      substrate: substrate,
      notes: notes.text.trim(),
      photoBytes: photo,
      photoName: photoName,
      additionalPhotos: List.unmodifiable(additionalPhotos),
      taxonName: species?.scientificName,
      taxonItalicId: species?.italicId,
      taxonGenusId: species is ItalicGenus ? (species as ItalicGenus).genusIdentifier : null,
      rank: species == null
          ? IdentificationRank.undetermined
          : species is ItalicGenus ? IdentificationRank.genus : manualNameRank(species!.scientificName),
      identificationMethod: species == null ? null : 'manual',
    );
    final o = mapPoint != null
        ? base.withMapPosition(
            mapPoint!.latitude,
            mapPoint!.longitude,
            selectedAt: mapSelectedAt,
            uncertaintyInMeters: mapPoint!.uncertaintyInMeters,
            terrainAltitude: mapPoint!.terrainAltitude,
            terrainSource: mapPoint!.altitudeReference,
          )
        : position?.applyTo(base) ?? base;
    try {
      await widget.store.save(o);
      if (!mounted) return;
      setState(() {
        photo = null;
        photoName = null;
        additionalPhotos.clear();
        species = null;
        position = null;
        mapPoint = null;
        mapSelectedAt = null;
        substrate = null;
        notes.clear();
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Salvata nel diario.')));
      widget.onSaved();
    } catch (_) {
      if (mounted) setState(() => error = 'Salvataggio non riuscito. Riprova.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    locationRequest++;
    if (locating) FieldLocation.cancel();
    notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF234C3A), Color(0xFF3D6A50)],
            ),
            borderRadius: BorderRadius.circular(24),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.add_a_photo_outlined,
                color: Color(0xFFD8E9BB),
                size: 32,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Nuova osservazione',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Foto, luogo e specie. Il tuo diario sul campo.',
                      style: TextStyle(color: Colors.white, height: 1.4),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        AspectRatio(
          aspectRatio: 16 / 9,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: photo == null
                ? Container(
                    color: const Color(0xFFE7EEE9),
                    child: const Center(
                      child: Icon(Icons.camera_alt_outlined, size: 58),
                    ),
                  )
                : Image.memory(photo!, fit: BoxFit.cover, cacheWidth: 1200),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            FilledButton.icon(
              key: const ValueKey('capture-camera'),
              onPressed: busy
                  ? null
                  : () => photo == null
                        ? pickPhoto(ImageSource.camera)
                        : addPhotos(true),
              icon: const Icon(Icons.camera_alt),
              label: Text(photo == null ? 'Scatta foto' : 'Aggiungi scatto'),
            ),
            OutlinedButton.icon(
              key: const ValueKey('capture-gallery'),
              onPressed: busy
                  ? null
                  : () => photo == null
                        ? pickPhoto(ImageSource.gallery)
                        : addPhotos(false),
              icon: const Icon(Icons.photo_library_outlined),
              label: Text(photo == null ? 'Galleria' : 'Aggiungi foto'),
            ),
          ],
        ),
        if (additionalPhotos.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            '${additionalPhotos.length + 1} foto nella stessa osservazione',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 90,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: additionalPhotos.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, index) => Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Image.memory(
                      additionalPhotos[index].bytes,
                      width: 90,
                      height: 90,
                      cacheWidth: 180,
                      fit: BoxFit.cover,
                    ),
                  ),
                  Positioned(
                    top: 0,
                    right: 0,
                    child: IconButton.filledTonal(
                      tooltip: 'Rimuovi foto aggiunta ${index + 1}',
                      onPressed: busy
                          ? null
                          : () => setState(
                              () => additionalPhotos.removeAt(index),
                            ),
                      icon: const Icon(Icons.close, size: 18),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
        if (error != null) ...[
          const SizedBox(height: 12),
          Text(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
        const SizedBox(height: 20),
        Card(
          child: ListTile(
            leading: const Icon(Icons.my_location),
            title: Text(
              locating
                  ? 'Ricerca satelliti… fino a 35 secondi'
                  : mapPoint != null
                  ? '${mapPoint!.latitude.toStringAsFixed(6)}, ${mapPoint!.longitude.toStringAsFixed(6)}'
                  : position == null
                  ? 'Posizione non acquisita'
                  : '${position!.latitude.toStringAsFixed(6)}, ${position!.longitude.toStringAsFixed(6)}',
            ),
            subtitle: mapPoint != null
                ? Text(
                    'Punto scelto sulla mappa${mapPoint!.uncertaintyInMeters == null ? " · incertezza non indicata" : " · incertezza stimata: ${MapUncertainty.label(mapPoint!.uncertaintyInMeters)} di raggio"}${mapPoint!.terrainAltitude == null ? ". Quota del terreno non disponibile." : ". Quota stimata: ${mapPoint!.terrainAltitude!.toStringAsFixed(0)} m s.l.m."}',
                  )
                : position == null
                ? const Text('Facoltativa. Puoi aggiungerla in seguito.')
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Accuratezza posizione ±${position!.accuracy.toStringAsFixed(1)} m',
                      ),
                      Text(
                        position!.seaLevelAltitude == null
                            ? 'Quota s.l.m. non disponibile'
                            : 'Quota ${position!.seaLevelAltitude!.toStringAsFixed(1)} m s.l.m.${position!.altitudeAccuracy == null ? " · accuratezza quota non disponibile" : " · ±${position!.altitudeAccuracy!.toStringAsFixed(1)} m"}',
                      ),
                      if (position!.satellitesUsed != null)
                        Text('Satelliti usati: ${position!.satellitesUsed}'),
                      if (!position!.precise)
                        const Text(
                          'Precisione limitata: prova ad aggiornare la misura all’aperto.',
                        ),
                      if (position!.mocked)
                        const Text('Posizione simulata dal dispositivo.'),
                    ],
                  ),
          ),
        ),
        Row(
          children: [
            Expanded(
              child: Tooltip(
                message: position == null
                    ? 'Acquisisci posizione'
                    : 'Aggiorna posizione',
                child: FilledButton.icon(
                  key: const ValueKey('capture-gps'),
                  onPressed: busy ? null : locate,
                  icon: const Icon(Icons.gps_fixed),
                  label: const Text('Usa GPS'),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                key: const ValueKey('capture-map'),
                onPressed: busy ? null : chooseMap,
                icon: const Icon(Icons.map_outlined),
                label: const Text('Scegli mappa'),
              ),
            ),
          ],
        ),
        if (locating) ...[
          const LinearProgressIndicator(),
          TextButton(
            onPressed: cancelLocate,
            child: const Text('Annulla misura GPS'),
          ),
        ],
        const SizedBox(height: 16),
        if (photo != null) ...[
          Card(
            child: ListTile(
              key: const ValueKey('capture-species'),
              leading: const Icon(Icons.eco_outlined),
              title: Text(species is ItalicGenus ? '${species!.scientificName} sp.' : species?.scientificName ?? 'Scegli genere o specie'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (species != null)
                    IconButton(
                      tooltip: 'Rimuovi scelta',
                      onPressed: busy
                          ? null
                          : () => setState(() => species = null),
                      icon: const Icon(Icons.close),
                    ),
                  const Icon(Icons.arrow_drop_down),
                ],
              ),
              onTap: busy
                  ? null
                  : () async {
                      final chosen = await Navigator.push<ItalicTaxon>(
                        context,
                        MaterialPageRoute(
                          builder: (_) => SpeciesPickerPage(
                            selectedId: species?.italicId,
                            selectedGenusId: species is ItalicGenus ? (species as ItalicGenus).genusIdentifier : null,
                            loadTaxa: widget.loadTaxa,
                          ),
                        ),
                      );
                      if (chosen != null && mounted) {
                        setState(() => species = chosen);
                      }
                    },
            ),
          ),
          const SizedBox(height: 16),
        ],
        DropdownButtonFormField<String>(
          initialValue: substrate,
          decoration: const InputDecoration(
            labelText: 'Substrato (facoltativo)',
            border: OutlineInputBorder(),
          ),
          items: substrates
              .map((s) => DropdownMenuItem(value: s, child: Text(s)))
              .toList(),
          onChanged: (v) => setState(() => substrate = v),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: notes,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Note di campo',
            border: OutlineInputBorder(),
            hintText: 'Habitat, esposizione, abbondanza, osservazioni…',
          ),
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: busy ? null : save,
          icon: busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.save_outlined),
          label: const Text('Salva osservazione'),
        ),
      ],
    );
  }
}
