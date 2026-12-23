import 'package:flutter/material.dart';
import '../app_store.dart';
import '../data/italic_reference_repository.dart';
import '../models/observation.dart';
import '../services/manual_species.dart';

class SpeciesPickerPage extends StatefulWidget {
  const SpeciesPickerPage({super.key, this.selectedId, this.selectedGenusId, this.loadTaxa});
  final int? selectedId;
  final String? selectedGenusId;
  final Future<List<ItalicTaxon>> Function()? loadTaxa;
  @override
  State<SpeciesPickerPage> createState() => _SpeciesPickerPageState();
}

class _SpeciesPickerPageState extends State<SpeciesPickerPage> {
  final search = TextEditingController();
  List<ItalicTaxon>? taxa;
  List<ItalicGenus> genera = [];
  bool genusMode = false;
  bool failed = false;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      failed = false;
      taxa = null;
    });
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
      if (mounted) setState(() => taxa = rows);
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = search.text.trim().toLowerCase();
    final rows =
        (genusMode ? genera : taxa)
            ?.where(
              (t) =>
                  query.isEmpty ||
                  (t is ItalicGenus && query == '${t.scientificName.toLowerCase()} sp.') ||
                  t.scientificName.toLowerCase().contains(query) ||
                  t.synonyms.any((s) => s.toLowerCase().contains(query)) ||
                  t.italicId?.toString() == query,
            )
            .toList() ??
        [];
    return Scaffold(
      appBar: AppBar(title: const Text('Scegli genere o specie')),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(8),
              child: SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('Specie')),
                  ButtonSegment(value: true, label: Text('Genere')),
                ],
                selected: {genusMode},
                onSelectionChanged: (value) => setState(() => genusMode = value.single),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: TextField(
                key: const ValueKey('species-picker-search'),
                controller: search,
                autocorrect: false,
                decoration: InputDecoration(
                  hintText: genusMode ? 'Cerca un genere' : 'Nome, sinonimo o ID',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Cancella ricerca',
                          onPressed: () => setState(search.clear),
                          icon: const Icon(Icons.close),
                        ),
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            if (failed) ...[
              const Text('Lista non disponibile.'),
              TextButton(onPressed: _load, child: const Text('Riprova')),
            ] else if (taxa == null)
              const LinearProgressIndicator()
            else if (rows.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text('Nessun taxon trovato.'),
              )
            else
              Expanded(
                child: ListView.builder(
                  itemCount: rows.length,
                  itemBuilder: (_, i) {
                    final taxon = rows[i];
                    return ListTile(
                      key: ValueKey(taxon is ItalicGenus ? 'pick-genus-${taxon.scientificName}' : 'pick-species-${taxon.italicId}'),
                      title: Text(taxon is ItalicGenus ? '${taxon.scientificName} sp.' : taxon.scientificName),
                      subtitle: taxon is ItalicGenus ? const Text('Identificazione al genere') :
                          (taxon.synonymMatchLabel(query) == null ? null : Text(taxon.synonymMatchLabel(query)!)),
                      trailing:
                          (taxon is ItalicGenus ? widget.selectedGenusId == taxon.genusIdentifier : widget.selectedId != null && widget.selectedId == taxon.italicId)
                          ? const Icon(Icons.check_circle)
                          : const Icon(Icons.chevron_right),
                      onTap: () => Navigator.pop(context, taxon),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Select first, then persist a copy. Cancelling or a write failure leaves the
/// observation, its photo, position and saved key path untouched.
Future<Observation?> chooseObservationSpecies(
  BuildContext context, {
  required AppStore store,
  required Observation observation,
  Future<List<ItalicTaxon>> Function()? loadTaxa,
}) async {
  final taxon = await Navigator.push<ItalicTaxon>(
    context,
    MaterialPageRoute(
      builder: (_) => SpeciesPickerPage(
        selectedId: observation.taxonItalicId,
        selectedGenusId: observation.taxonGenusId,
        loadTaxa: loadTaxa,
      ),
    ),
  );
  if (taxon == null || !context.mounted) return null;
  final updated = assignSpecies(observation, taxon);
  try {
    await store.save(updated);
    return updated;
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Identificazione non salvata. Riprova.')),
      );
    }
    return null;
  }
}
