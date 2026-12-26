import 'package:flutter/material.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/link.dart';
import '../models/observation.dart';
import '../services/field_dataset.dart';
import '../services/dataset_export_jobs.dart';
import '../services/diary_filter.dart';
import 'observation_export_page.dart';
import '../services/inaturalist_auth.dart';
import '../services/inaturalist_upload.dart';
import '../widgets/inaturalist_connection.dart';

class INaturalistSharePage extends StatefulWidget {
  const INaturalistSharePage({
    super.key,
    required this.observations,
    this.sender,
    this.dataset,
    this.recordedBy = '',
    this.identifiedBy = '',
    this.auth,
    this.uploader,
  });
  final List<Observation> observations;
  final ObservationShareSender? sender;
  final FieldDataset? dataset;
  final String recordedBy, identifiedBy;
  final INaturalistAuth? auth;
  final INaturalistUploader? uploader;
  @override
  State<INaturalistSharePage> createState() => _INaturalistSharePageState();
}

class _INaturalistSharePageState extends State<INaturalistSharePage> {
  bool busy = false, includeGps = false, includeFreeText = false;
  final selected = <String>{};
  final statuses = <String, Map<String, Object?>>{};
  int? statusAccount;
  bool loadingStatuses = false;
  Future<void> loadStatuses() async {
    final account = auth.session?.userId;
    if (account == null || loadingStatuses) return;
    loadingStatuses = true;
    try {
      final loaded = <String, Map<String, Object?>>{};
      for (final o in widget.observations) {
        final value = await uploader.status(o);
        if (value != null) loaded[o.id] = value;
      }
      if (mounted && auth.session?.userId == account)
        setState(() {
          statuses
            ..clear()
            ..addAll(loaded);
          statusAccount = account;
          sent.clear();
          for (final entry in loaded.entries) {
            final id = entry.value['remoteId'];
            if (id is int)
              sent[entry.key] = Uri.parse(
                'https://www.inaturalist.org/observations/$id',
              );
          }
        });
    } catch (_) {
      /* A missing local journal must not prevent preview. */
    } finally {
      loadingStatuses = false;
    }
  }

  ItalianRegions? regions;
  INaturalistAuth get auth => widget.auth ?? INaturalistAuth.shared;
  late final INaturalistUploader uploader =
      widget.uploader ?? INaturalistUploader(auth: auth);
  final sent = <String, Uri>{};
  INaturalistPrivacy privacy = INaturalistPrivacy.private;
  @override
  void initState() {
    super.initState();
    regions = widget.dataset?.regions;
    auth.addListener(refresh);
    auth.load().then((_) => loadStatuses()).catchError((Object _) {});
    ItalianRegions.load()
        .then((value) {
          if (mounted) setState(() => regions = value);
        })
        .catchError((Object _) {});
  }

  void refresh() {
    if (!mounted) return;
    setState(() {
      if (statusAccount != auth.session?.userId) {
        statuses.clear();
        sent.clear();
      }
    });
    loadStatuses();
  }

  @override
  void dispose() {
    auth.removeListener(refresh);
    super.dispose();
  }

  Future<void> publish(Observation observation) async {
    final account = auth.session?.userId;
    if (account == null) return;
    final effective = inaturalistEffective(observation, data);
    final photos = observation.photos.where((p) => p.bytes.isNotEmpty).toList();
    final journal = statuses[observation.id];
    final previousHashes = (journal?['photoHashes'] as List?)?.toList();
    final chosen = <int>{};
    for (var i = 0; i < photos.length; i++) {
      if (previousHashes == null) {
        chosen.add(i);
      } else if (previousHashes.remove(
        sha256.convert(photos[i].bytes).toString(),
      )) {
        chosen.add(i);
      }
    }
    final plot = data.plots
        .where((p) => p.id == (observation.plotId ?? observation.sourcePlotId))
        .firstOrNull;
    bool gps = journal?['includesGps'] as bool? ?? includeGps,
        freeText = journal?['includesFreeText'] as bool? ?? includeFreeText,
        searching = false;
    String? taxonMessage;
    bool updateExisting = false;
    int? taxonId = journal?['taxonId'] as int?;
    var visibility = journal == null
        ? privacy
        : switch (journal['privacy']) {
            'private' => INaturalistPrivacy.private,
            'obscured' => INaturalistPrivacy.obscured,
            _ => INaturalistPrivacy.open,
          };
    Map<String, Object?> payload() => inaturalistObservationPayload(
      observation,
      data,
      includeGps: gps,
      privacy: visibility,
      recordedBy: widget.recordedBy,
      identifiedBy: widget.identifiedBy,
      includeFreeText: freeText,
      verifiedTaxonId: taxonId,
    );
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: const Text('Invia a iNaturalist'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Account: ${auth.session?.login}'),
                  const SizedBox(height: 12),
                  Text(
                    'Identificazione',
                    style: Theme.of(ctx).textTheme.titleMedium,
                  ),
                  Text(
                    '${observation.displayTaxonName ?? 'Non determinato'} · ${observation.identificationRankLabel}',
                  ),
                  if (observation.rank != IdentificationRank.undetermined)
                    TextButton.icon(
                      onPressed: searching
                          ? null
                          : () async {
                              update(() {
                                searching = true;
                                taxonId = null;
                                taxonMessage = null;
                              });
                              try {
                                final match = await uploader.exactTaxon(
                                  observation,
                                );
                                if (!ctx.mounted) return;
                                update(() {
                                  taxonMessage = match == null
                                      ? 'Nessuna corrispondenza univoca: invio del nome originale.'
                                      : 'Corrispondenza: ${match['name']} (${match['rank']})';
                                  taxonId = match?['id'] as int?;
                                });
                              } catch (_) {
                                if (ctx.mounted)
                                  update(
                                    () => taxonMessage =
                                        'Ricerca non disponibile: puoi inviare il nome originale.',
                                  );
                              } finally {
                                if (ctx.mounted)
                                  update(() => searching = false);
                              }
                            },
                      icon: const Icon(Icons.search),
                      label: Text(
                        searching ? 'Ricerca…' : 'Verifica taxon iNaturalist',
                      ),
                    ),
                  if (taxonMessage != null) Text(taxonMessage!),
                  if (taxonId != null)
                    TextButton(
                      onPressed: () => update(() {
                        taxonId = null;
                        taxonMessage = 'Invio del nome originale.';
                      }),
                      child: const Text('Usa solo il nome originale'),
                    ),
                  const Divider(),
                  Text(
                    'Data e luogo',
                    style: Theme.of(ctx).textTheme.titleMedium,
                  ),
                  Text('Data: ${effective.eventDate}'),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Includi posizione e quota'),
                    value: gps,
                    onChanged: (v) => update(() => gps = v),
                  ),
                  if (gps && effective.hasPosition) ...[
                    Text(
                      'Coordinate: ${effective.latitude}, ${effective.longitude}',
                    ),
                    Text(
                      'Origine: ${effective.positionProvider ?? 'Non specificata'}',
                    ),
                    Text(
                      'Incertezza: ${effective.positionUncertaintyInMeters == null ? 'non disponibile' : '${effective.positionUncertaintyInMeters} m'}',
                    ),
                  ] else
                    const Text('Senza coordinate'),
                  if (gps)
                    Text(
                      'Quota: ${effective.seaLevelAltitude ?? effective.gpsAltitude ?? 'non disponibile'}${effective.seaLevelAltitude != null || effective.gpsAltitude != null ? ' m' : ''}',
                    ),
                  DropdownButtonFormField<INaturalistPrivacy>(
                    initialValue: visibility,
                    decoration: const InputDecoration(
                      labelText: 'Visibilità coordinate',
                    ),
                    items: [
                      for (final v in INaturalistPrivacy.values)
                        DropdownMenuItem(
                          value: v,
                          child: Text(privacyLabel(v)),
                        ),
                    ],
                    onChanged: (v) {
                      if (v != null) update(() => visibility = v);
                    },
                  ),
                  const Divider(),
                  Text(
                    'Dati ecologici e plot',
                    style: Theme.of(ctx).textTheme.titleMedium,
                  ),
                  if (plot != null)
                    Text(
                      'Informazioni del plot: ${plot.name} · ${plot.areaM2 ?? 'area non disponibile'}${plot.areaM2 != null ? ' m²' : ''}',
                    ),
                  if (effective.positionProvider == 'plot')
                    const Text(
                      'Posizione, incertezza e quota ereditate dal plot quando presenti.',
                    ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Includi substrato, note e nome plot'),
                    subtitle: const Text(
                      'Sono pubblici anche con coordinate private. Verifica che non rivelino luoghi sensibili.',
                    ),
                    value: freeText,
                    onChanged: (v) => update(() => freeText = v),
                  ),
                  const Divider(),
                  Text(
                    'Foto (${chosen.length}/${photos.length})',
                    style: Theme.of(ctx).textTheme.titleMedium,
                  ),
                  for (var i = 0; i < photos.length; i++)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      secondary: Image.memory(
                        photos[i].bytes,
                        width: 48,
                        height: 48,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) =>
                            const Icon(Icons.image_not_supported),
                      ),
                      title: Text('Foto ${i + 1}'),
                      value: chosen.contains(i),
                      onChanged: (v) => update(() {
                        if (v == true) {
                          chosen.add(i);
                        } else {
                          chosen.remove(i);
                        }
                      }),
                    ),
                  if (chosen.isEmpty)
                    const Text(
                      'Nessuna foto: verrà inviata un’osservazione senza documentazione fotografica.',
                    ),
                  const Divider(),
                  Text(
                    'Anteprima dei campi nativi',
                    style: Theme.of(ctx).textTheme.titleMedium,
                  ),
                  for (final entry in payload().entries.where(
                    (e) => e.key != 'description',
                  ))
                    Text('${entry.key}: ${entry.value ?? 'aperta'}'),
                  const SizedBox(height: 8),
                  Text(
                    'Descrizione pubblica (metadati aggiuntivi)',
                    style: Theme.of(ctx).textTheme.titleMedium,
                  ),
                  SelectableText(payload()['description'] as String),
                  if (!freeText)
                    const Text(
                      'Note, substrato e nome plot rimangono nel diario.',
                    ),
                  const Text(
                    'Le foto inviate via API sono ricodificate senza i metadati EXIF originali. Controlla anche eventuali dettagli riconoscibili nelle immagini.',
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Annulla'),
            ),
            if (journal?['complete'] == true &&
                journal?['remoteDescriptionHash'] != null)
              TextButton(
                onPressed: searching
                    ? null
                    : () {
                        updateExisting = true;
                        Navigator.pop(ctx, true);
                      },
                child: const Text('Aggiorna solo descrizione'),
              ),
            FilledButton(
              onPressed: searching ? null : () => Navigator.pop(ctx, true),
              child: const Text('Conferma invio'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted || auth.session?.userId != account)
      return;
    final upload = observation.copy();
    final picked = [
      for (var i = 0; i < photos.length; i++)
        if (chosen.contains(i)) photos[i],
    ];
    upload.photoBytes = picked.firstOrNull?.bytes;
    upload.photoName = picked.firstOrNull?.name;
    upload.additionalPhotos = picked.skip(1).toList();
    setState(() => busy = true);
    try {
      final result = updateExisting
          ? await uploader.updateDescription(upload, payload())
          : await uploader.send(upload, payload());
      if (!mounted) return;
      setState(() => sent[observation.id] = result.url);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            updateExisting
                ? 'Descrizione aggiornata; foto e tassonomia conservate.'
                : result.alreadySent
                ? 'Già inviata: apri l’osservazione su iNaturalist.'
                : 'Osservazione e foto inviate a iNaturalist.',
          ),
        ),
      );
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              e is INaturalistFailure
                  ? e.message
                  : 'Invio non confermato. Riprova: il controllo evita di creare duplicati.',
            ),
          ),
        );
    } finally {
      if (mounted) {
        setState(() => busy = false);
        await loadStatuses();
      }
    }
  }

  Future<void> publishSelected() async {
    // Each selected observation has its own confirmation, preview and checkpoint.
    for (final o in widget.observations.where((o) => selected.contains(o.id))) {
      if (!mounted || auth.session == null) break;
      if (statuses[o.id]?['complete'] == true) continue;
      await publish(o);
    }
  }

  FieldDataset get data => FieldDataset(
    observations: widget.dataset?.observations ?? widget.observations,
    plots: widget.dataset?.plots ?? [],
    regions: regions,
  );
  String notesFor(Observation o) {
    final record = data
        .records(
          includeGps: includeGps,
          recordedBy: widget.recordedBy,
          identifiedBy: widget.identifiedBy,
        )
        .where((r) => r['occurrenceID'] == 'urn:italicgo:occurrence:${o.id}')
        .firstOrNull;
    return record == null ? '' : data.completeNotes(record);
  }

  Future<void> package(BuildContext ctx) async {
    final box = ctx.findRenderObject() as RenderBox?;
    final origin = box == null
        ? null
        : box.localToGlobal(Offset.zero) & box.size;
    setState(() => busy = true);
    try {
      final file = await buildDatasetExport(
        DatasetExportJob(
          data,
          forINaturalist: true,
          includeGps: includeGps,
          recordedBy: widget.recordedBy,
          identifiedBy: widget.identifiedBy,
        ),
      );
      if (!mounted) return;
      await (widget.sender ?? SharePlus.instance.share)(
        ShareParams(
          title: 'Dati DoLichens / iNaturalist',
          files: [XFile.fromData(file.bytes, mimeType: file.mimeType)],
          fileNameOverrides: [file.name],
          sharePositionOrigin: origin,
          downloadFallbackEnabled: true,
          mailToFallbackEnabled: false,
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Pacchetto non creato. Riprova con un numero minore di foto.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> share(Observation o, BuildContext buttonContext) async {
    final bytes = o.photoBytes;
    if (bytes == null || bytes.isEmpty || busy) return;
    final box = buttonContext.findRenderObject() as RenderBox?;
    final origin = box == null
        ? null
        : box.localToGlobal(Offset.zero) & box.size;
    setState(() => busy = true);
    try {
      final name = FieldDataset.photoFileName(o).split('/').last;
      final extension = name.split('.').last;
      final imageOnly = defaultTargetPlatform == TargetPlatform.iOS;
      // iNaturalist's iOS extension activates for images, not mixed image/text
      // items. share_plus creates a separate activity item for non-empty text.
      // Keep the iPhone payload image-only; the complete record remains in the
      // explicit copy action and package export. Android can keep EXTRA_TEXT.
      await (widget.sender ?? SharePlus.instance.share)(
        ShareParams(
          // Also applies to the iPhone web app when Web Share is supported.
          title: imageOnly ? null : o.taxonName ?? 'Foto per iNaturalist',
          text: imageOnly ? null : notesFor(o),
          files: [
            XFile.fromData(
              bytes,
              mimeType: extension == 'jpg' || extension == 'jpeg'
                  ? 'image/jpeg'
                  : 'image/$extension',
            ),
          ],
          fileNameOverrides: [name],
          sharePositionOrigin: origin,
          downloadFallbackEnabled: true,
          mailToFallbackEnabled: false,
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Condivisione non disponibile. Puoi salvare la foto e importarla da iNaturalist.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Condividi con iNaturalist')),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        INaturalistConnection(auth: auth),
        if (auth.configured && auth.session != null)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'Invia direttamente foto, nome e posizione. Controlla i dati prima di confermare.',
            ),
          ),
        const Text(
          'Puoi anche scegliere iNaturalist dal menu di condivisione del telefono.',
        ),
        const SizedBox(height: 12),
        const Text(
          'Su iPhone usa la nuova app iNaturalist; Classic non riceve foto condivise. Nel browser si scarica il file.',
        ),
        const SizedBox(height: 12),
        const Text(
          'Su iPhone viene condivisa solo la foto, così iNaturalist può comparire nel menu. La scheda completa si copia con il pulsante dedicato. Le foto originali possono contenere proprie coordinate. L’invio diretto usa invece i dati del diario.',
        ),
        SwitchListTile(
          key: const ValueKey('inat-include-location'),
          contentPadding: EdgeInsets.zero,
          title: const Text('Includi posizione e quota'),
          value: includeGps,
          onChanged: busy ? null : (v) => setState(() => includeGps = v),
        ),
        if (auth.session != null)
          DropdownButtonFormField<INaturalistPrivacy>(
            initialValue: privacy,
            decoration: const InputDecoration(
              labelText: 'Posizione su iNaturalist',
            ),
            items: [
              for (final value in INaturalistPrivacy.values)
                DropdownMenuItem(
                  value: value,
                  child: Text(privacyLabel(value)),
                ),
            ],
            onChanged: busy
                ? null
                : (v) {
                    if (v != null) setState(() => privacy = v);
                  },
          ),
        const Text(
          'Con il menu del telefono puoi copiare la scheda DoLichens e incollarla nelle note di iNaturalist.',
        ),
        const SizedBox(height: 12),
        Builder(
          builder: (ctx) => OutlinedButton.icon(
            key: const ValueKey('inat-complete-package'),
            onPressed: busy ? null : () => package(ctx),
            icon: const Icon(Icons.folder_zip_outlined),
            label: const Text('Esporta pacchetto completo'),
          ),
        ),
        const Text(
          'Il pacchetto ZIP contiene tabelle DoLichens, CSV per il sito iNaturalist e foto da associare dopo l’importazione.',
        ),
        const SizedBox(height: 16),
        if (widget.observations.isEmpty)
          const Text(
            'Non ci sono foto da condividere. Per una specie annotata nella lista puoi creare manualmente un’osservazione su iNaturalist.',
          ),
        if (widget.observations.length > 1 && auth.session != null) ...[
          FilledButton.icon(
            onPressed: busy || selected.isEmpty ? null : publishSelected,
            icon: const Icon(Icons.cloud_upload_outlined),
            label: Text('Invia selezionate (${selected.length})'),
          ),
          TextButton(
            onPressed: busy
                ? null
                : () => setState(() {
                    selected.clear();
                    selected.addAll(
                      widget.observations
                          .where((o) => statuses[o.id]?['complete'] != true)
                          .map((o) => o.id),
                    );
                  }),
            child: const Text('Seleziona tutte le osservazioni non completate'),
          ),
        ],
        if (data.plots.isNotEmpty)
          const Text(
            'Le specie presenti soltanto nella lista del plot non vengono pubblicate automaticamente.',
          ),
        for (final o in widget.observations)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.observations.length > 1 && auth.session != null)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Seleziona osservazione'),
                      value: selected.contains(o.id),
                      onChanged: busy
                          ? null
                          : (v) => setState(() {
                              if (v == true) {
                                selected.add(o.id);
                              } else {
                                selected.remove(o.id);
                              }
                            }),
                    ),
                  Text(
                    o.taxonName ?? 'Non determinato',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Text(
                    '${o.eventDate.day}/${o.eventDate.month}/${o.eventDate.year}',
                  ),
                  Text('${o.photos.length} foto'),
                  if (statuses[o.id] case final state?)
                    Text(
                      state['complete'] == true
                          ? 'Pubblicata su iNaturalist · ID ${state['remoteId']} · ${state['completedAt'] ?? ''}'
                          : 'Invio incompleto · ${(state['photos'] as List? ?? []).where((p) => p is Map && p['complete'] == true).length}/${(state['photos'] as List? ?? []).length} foto',
                    ),
                  if (auth.session != null)
                    FilledButton.icon(
                      key: ValueKey('inat-publish-${o.id}'),
                      onPressed: busy ? null : () => publish(o),
                      icon: const Icon(Icons.cloud_upload_outlined),
                      label: Text(
                        statuses[o.id]?['complete'] == true
                            ? 'Verifica invio'
                            : statuses.containsKey(o.id)
                            ? 'Riprendi invio'
                            : 'Invia foto e dati',
                      ),
                    ),
                  if (sent[o.id] != null)
                    Link(
                      uri: sent[o.id]!,
                      target: LinkTarget.blank,
                      builder: (_, follow) => TextButton(
                        onPressed: follow,
                        child: Text(
                          statuses[o.id]?['complete'] == true
                              ? 'Apri / aggiorna su iNaturalist'
                              : 'Apri osservazione su iNaturalist',
                        ),
                      ),
                    ),
                  if (o.photoBytes?.isNotEmpty == true)
                    Builder(
                      builder: (ctx) => FilledButton.icon(
                        key: ValueKey('inat-photo-${o.id}'),
                        onPressed: busy ? null : () => share(o, ctx),
                        icon: const Icon(Icons.ios_share),
                        label: const Text('Condividi foto → iNaturalist'),
                      ),
                    ),
                  TextButton.icon(
                    onPressed: busy
                        ? null
                        : () async {
                            await Clipboard.setData(
                              ClipboardData(text: notesFor(o)),
                            );
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Scheda DoLichens copiata. Incollala nelle note di iNaturalist.',
                                  ),
                                ),
                              );
                            }
                          },
                    icon: const Icon(Icons.copy),
                    label: const Text('Copia scheda DoLichens completa'),
                  ),
                ],
              ),
            ),
          ),
        Link(
          uri: Uri.parse('https://www.inaturalist.org/observations/upload'),
          target: LinkTarget.blank,
          builder: (_, follow) => TextButton(
            onPressed: follow,
            child: const Text('Apri caricamento sul sito iNaturalist'),
          ),
        ),
      ],
    ),
  );
}

String privacyLabel(INaturalistPrivacy value) => switch (value) {
  INaturalistPrivacy.private => 'Privata',
  INaturalistPrivacy.obscured => 'Oscurata',
  INaturalistPrivacy.open => 'Pubblica',
};
