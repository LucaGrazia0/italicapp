import 'package:flutter/material.dart';
import '../app_store.dart';
import '../data/italic_reference_repository.dart';
import '../models/observation.dart';
import '../services/manual_species.dart';

export '../services/manual_species.dart' show manualNameRank;

class SpeciesNamePage extends StatefulWidget {
  const SpeciesNamePage({
    super.key,
    required this.store,
    required this.observation,
    this.loadTaxa,
  });
  final AppStore store;
  final Observation observation;
  final Future<List<ItalicTaxon>> Function()? loadTaxa;
  @override
  State<SpeciesNamePage> createState() => _SpeciesNamePageState();
}

class _SpeciesNamePageState extends State<SpeciesNamePage> {
  late final name = TextEditingController(
    text: widget.observation.taxonName ?? '',
  );
  List<ItalicTaxon> taxa = [];
  List<ItalicGenus> genera = [];
  ItalicTaxon? selected;
  bool loading = true, busy = false;
  String? error, catalogueError;
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> load() async {
    setState(() => loading = true);
    try {
      final List<ItalicTaxon> rows;
      if (widget.loadTaxa != null) {
        rows = await widget.loadTaxa!();
        genera = ItalicGenus.fromTaxa(rows);
      } else {
        final repo = ItalicReferenceRepository();
        await repo.load();
        rows = repo.taxa;
        genera = repo.genera;
      }
      if (mounted) {
        setState(() {
          taxa = rows;
          catalogueError = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => catalogueError =
              'Suggerimenti non disponibili. Puoi comunque salvare il nome scritto.',
        );
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  ItalicTaxon? exactTaxon(String input) {
    if (selected != null && selected!.scientificName == input) return selected;
    final normalized = input.toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    final genusName = normalized.replaceFirst(RegExp(r' sp\.?$'), '');
    for (final genus in genera) {
      if (genus.scientificName.toLowerCase() == genusName) return genus;
    }
    final accepted = taxa.where((t) =>
        t.scientificName.toLowerCase() == normalized).toList();
    if (accepted.isNotEmpty) return accepted.length == 1 ? accepted.single : null;
    final matches = taxa
        .where(
          (t) =>
              t.synonyms.any((s) => s.toLowerCase() == normalized) ||
              RegExp(
                    r'^[^ ]+ [^ ]+',
                  ).firstMatch(t.scientificName.toLowerCase())?.group(0) ==
                  normalized,
        )
        .toList();
    return matches.length == 1 ? matches.single : null;
  }

  Future<void> save() async {
    final input = name.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (input.isEmpty) {
      setState(() => error = 'Scrivi il nome da salvare.');
      return;
    }
    if (busy || loading) return;
    setState(() {
      busy = true;
      error = null;
    });
    final taxon = exactTaxon(input);
    final updated = taxon != null
        ? assignSpecies(widget.observation, taxon)
        : (widget.observation.copy()
          ..taxonName = input
          ..taxonItalicId = null
          ..taxonGenusId = null
          ..rank = manualNameRank(input)
          ..identificationMethod = 'manual');
    try {
      await widget.store.save(updated);
      final original = widget.observation;
      original
        ..taxonName = updated.taxonName
        ..taxonItalicId = updated.taxonItalicId
        ..taxonGenusId = updated.taxonGenusId
        ..rank = updated.rank
        ..identificationMethod = 'manual';
      if (mounted) Navigator.pop(context, updated);
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'Nome non salvato. I dati precedenti restano conservati. Riprova.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final query = name.text.trim().toLowerCase();
    final suggestions = query.length < 2
        ? <ItalicTaxon>[]
        : taxa
              .where(
                (t) =>
                    t.scientificName.toLowerCase().contains(query) ||
                    t.synonyms.any((s) => s.toLowerCase().contains(query)),
              )
              .take(25)
              .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Scrivi nome del taxon')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            'Scrivi un nome o scegli un suggerimento. Verrà salvato come attribuzione manuale.',
          ),
          const SizedBox(height: 16),
          TextField(
            key: const ValueKey('manual-species-name'),
            controller: name,
            enabled: !busy,
            autocorrect: false,
            decoration: const InputDecoration(
              labelText: 'Nome scientifico',
              hintText: 'Es. Physcia sp. o Physcia adscendens',
              prefixIcon: Icon(Icons.edit_note),
            ),
            onChanged: (_) => setState(() => selected = null),
          ),
          if (widget.observation.identificationPath != null)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Text(
                'Il percorso precedente resta disponibile come storico: il nome scritto manualmente non viene attribuito a quel percorso.',
              ),
            ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const ValueKey('save-manual-species'),
            onPressed: busy || loading ? null : save,
            icon: const Icon(Icons.save_outlined),
            label: Text(busy ? 'Salvataggio…' : 'Salva nome nel diario'),
          ),
          if (loading) const LinearProgressIndicator(),
          if (catalogueError != null)
            TextButton(onPressed: load, child: Text(catalogueError!)),
          if (suggestions.isNotEmpty) ...[
            const SizedBox(height: 16),
            const Text('Suggerimenti dalla checklist'),
            for (final t in suggestions)
              ListTile(
                key: ValueKey('manual-taxon-${t.italicId}'),
                title: Text(t.scientificName),
                subtitle: t.synonymMatchLabel(query) == null ? null : Text(t.synonymMatchLabel(query)!),
                trailing: selected?.italicId == t.italicId
                    ? const Icon(Icons.check_circle)
                    : const Icon(Icons.north_west),
                onTap: busy
                    ? null
                    : () => setState(() {
                        selected = t;
                        name.text = t.scientificName;
                      }),
              ),
          ],
        ],
      ),
    );
  }
}
