import 'dart:convert';
import 'scientific_data.dart';
import 'revision_cache.dart';

class ItalicTaxon {
  const ItalicTaxon({
    required this.scientificName,
    this.italicId,
    this.synonyms = const [],
    this.distribution,
    this.description,
    this.note,
    this.growthForm,
    this.substrata,
    this.photobiont,
    this.reproductiveStrategy,
    this.climaticAffinity,
    this.belts = const {},
    this.ecologicalScales = const {},
    this.sourceUrl,
    this.ecologyCodes = const {},
    this.ecologicalTraits = const {},
  });

  final String scientificName;
  final int? italicId;
  final List<String> synonyms;
  final String? distribution,
      description,
      note,
      growthForm,
      substrata,
      photobiont,
      reproductiveStrategy,
      climaticAffinity,
      sourceUrl;
  final Map<String, dynamic> belts;
  final Map<String, dynamic> ecologicalScales;
  final Map<String, String> ecologyCodes;
  final Map<String, String> ecologicalTraits;

  List<String> matchingSynonyms(String query) {
    final q = query.trim().toLowerCase();
    return q.isEmpty ? const [] : synonyms.where(
      (s) => s.toLowerCase().contains(q),
    ).toSet().toList();
  }

  String? synonymMatchLabel(String query) {
    final matches = matchingSynonyms(query);
    return matches.isEmpty ? null : 'Trovato tramite il sinonimo: ${matches.join('; ')}';
  }

  factory ItalicTaxon.fromMap(Map<String, dynamic> m) => ItalicTaxon(
    scientificName: m['scientificName']?.toString() ?? '',
    italicId: (m['italicId'] as num?)?.toInt(),
    synonyms: (m['synonyms'] as List? ?? const [])
        .map((e) => e.toString())
        .toList(),
    distribution: m['distribution']?.toString(),
    description: m['description']?.toString(),
    note: m['note']?.toString(),
    growthForm: m['growthForm']?.toString(),
    substrata: m['substrata']?.toString(),
    photobiont: m['photobiont']?.toString(),
    reproductiveStrategy: m['reproductiveStrategy']?.toString(),
    climaticAffinity: m['climaticAffinity']?.toString(),
    belts: Map<String, dynamic>.from(m['belts'] as Map? ?? const {}),
    ecologicalScales: Map<String, dynamic>.from(
      m['ecologicalScales'] as Map? ?? const {},
    ),
    sourceUrl: m['sourceUrl']?.toString(),
    ecologyCodes: (m['ecologyCodes'] as Map? ?? const {}).map(
      (k, v) => MapEntry(k.toString(), v.toString()),
    ),
    ecologicalTraits: (m['ecologicalTraits'] as Map? ?? const {}).map(
      (k, v) => MapEntry(k.toString(), v.toString()),
    ),
  );
}

/// A genus is a separate catalogue entry, never a synthetic species.
class ItalicGenus extends ItalicTaxon {
  const ItalicGenus({required String name, this.catalogId, this.authorName})
      : super(scientificName: name);
  final int? catalogId;
  final String? authorName;
  String get genusIdentifier => catalogId == null
      ? 'italic-checklist-genus:$scientificName'
      : 'italic-genus:$catalogId';

  static List<ItalicGenus> fromTaxa(Iterable<ItalicTaxon> taxa,
      {Map<String, ItalicGenus> catalogue = const {}}) {
    final names = taxa.map((t) => t.scientificName.split(' ').first).toSet().toList()..sort();
    return [for (final name in names) catalogue[name] ?? ItalicGenus(name: name)];
  }
}

class ItalicSnapshotMetadata {
  const ItalicSnapshotMetadata({
    required this.source,
    required this.sourceName,
    required this.count,
    required this.status,
    this.generatedAt,
    this.ecologyTaxa = 0,
  });
  final String source, sourceName, status;
  final int count;
  final DateTime? generatedAt;
  final int ecologyTaxa;
}

class ItalicReferenceRepository {
  static final _cache = RevisionCache<ItalicReferenceRepository>();
  List<ItalicTaxon> _taxa = const [];
  ItalicSnapshotMetadata? metadata;
  List<ItalicTaxon> get taxa => _taxa;
  List<ItalicGenus> genera = const [];

  ItalicTaxon? byId(int id) {
    for (final taxon in taxa) {
      if (taxon.italicId == id) return taxon;
    }
    return null;
  }

  ItalicGenus? genusById(String id) {
    for (final genus in genera) {
      if (genus.genusIdentifier == id ||
          'italic-checklist-genus:${genus.scientificName}' == id) {
        return genus;
      }
    }
    return null;
  }

  Future<void> load({int? revision}) async {
    final snapshot = await _cache.load((key) async {
      final repository = ItalicReferenceRepository();
      await repository._read(revision: key);
      return repository;
    }, revision: revision);
    _taxa = snapshot.taxa;
    genera = snapshot.genera;
    metadata = snapshot.metadata;
  }

  Future<void> _read({int? revision}) async {
    final raw = await ScientificData.loadString(
      'assets/italic/italic_checklist.json',
      revision: revision,
    );
    final data = jsonDecode(raw) as Map<String, dynamic>;
    final meta = Map<String, dynamic>.from(data['metadata'] as Map? ?? {});
    _taxa =
        (data['taxa'] as List? ?? const [])
            .whereType<Map>()
            .map((e) => ItalicTaxon.fromMap(Map<String, dynamic>.from(e)))
            .where((e) => e.scientificName.isNotEmpty)
            .toList()
          ..sort(
            (a, b) => a.scientificName.toLowerCase().compareTo(
              b.scientificName.toLowerCase(),
            ),
          );
    _taxa = List.unmodifiable(_taxa);
    final genusCatalogue = <String, ItalicGenus>{};
    final ambiguousGenera = <String>{};
    try {
      final raw = await ScientificData.loadString(
        'assets/italic/italic_genus_keys.json', revision: revision,
      );
      for (final row in (jsonDecode(raw)['keys'] as List).whereType<Map>()) {
        final name = row['genus'] as String?;
        if (name != null && name.isNotEmpty && !ambiguousGenera.contains(name)) {
          if (genusCatalogue.containsKey(name)) {
            genusCatalogue.remove(name);
            ambiguousGenera.add(name);
            continue;
          }
          genusCatalogue[name] = ItalicGenus(name: name,
            catalogId: (row['id'] as num?)?.toInt(),
            authorName: row['name'] as String?);
        }
      }
    } catch (_) {
      // The accepted checklist still identifies genera by their canonical names.
    }
    genera = List.unmodifiable(ItalicGenus.fromTaxa(_taxa, catalogue: genusCatalogue));
    metadata = ItalicSnapshotMetadata(
      source: meta['source']?.toString() ?? '',
      sourceName: meta['source_name']?.toString() ?? 'ITALIC 8.0',
      count: (meta['count'] as num?)?.toInt() ?? _taxa.length,
      status: meta['status']?.toString() ?? 'unknown',
      ecologyTaxa:
          ((meta['ecology_enrichment'] as Map?)?['matched_taxa'] as num?)
              ?.toInt() ??
          0,
      generatedAt: meta['generated_at'] == null
          ? null
          : DateTime.tryParse(meta['generated_at'].toString()),
    );
  }

  List<ItalicTaxon> search(String query, {int limit = 200}) {
    final q = query.trim().toLowerCase();
    Iterable<ItalicTaxon> x = _taxa;
    if (q.isNotEmpty) {
      x = x.where(
        (t) =>
            t.scientificName.toLowerCase().contains(q) ||
            t.synonyms.any((s) => s.toLowerCase().contains(q)),
      );
    }
    return x.take(limit).toList();
  }
}
