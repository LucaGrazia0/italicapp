import '../data/italic_reference_repository.dart';
import 'taxon_presentation.dart';

/// Only the unambiguously ordered mountain belts belong to this schematic.
/// The remaining ITALIC units describe distinct geographical/climatic contexts.
const mountainBelts = ['Alpine belt', 'Subalpine belt', 'Montane belt'];

const beltLabels = {
  'Alpine belt': 'Alpina',
  'Subalpine belt': 'Subalpina',
  'Oromediterranean belt': 'Oromediterranea',
  'Montane belt': 'Montana',
  'Submediterranean belt': 'Submediterranea',
  'Padanian area': 'Area padana',
  'Humid submediterranean belt': 'Submediterranea umida',
  'Humid mediterranean belt': 'Mediterranea umida',
  'Dry mediterranean belt': 'Mediterranea secca',
};

/// The import script decodes the original ecology2 codes 0..8 into strings.
/// This view never converts ordinal classes into continuous quantities.
class BeltFrequency {
  BeltFrequency(dynamic value) : raw = value?.toString() ?? '' {
    final normalized = raw.trim().toLowerCase();
    final index = italicFrequencies.indexOf(normalized);
    code = index < 0 ? null : index;
  }

  final String raw;
  late final int? code;
  bool get missing => raw.trim().isEmpty;
  bool get absent => code == 0;
  bool get unrecognized => !missing && code == null;
  String get label => code != null
      ? italicFrequencyLabels[code!]
      : missing
      ? 'Non disponibile'
      : 'Valore non riconosciuto';
}

bool hasMountainData(Map<String, dynamic> belts) =>
    mountainBelts.any((belt) => BeltFrequency(belts[belt]).code != null);

List<String> otherBeltKeys(Map<String, dynamic> belts) => [
  ...italicBelts.where((belt) => !mountainBelts.contains(belt)),
  ...belts.keys.where((belt) => !italicBelts.contains(belt)),
];

/// All official units belong to the categorical profile, including the
/// non-mountain climatic and geographical units.
bool hasBeltProfileData(Map<String, dynamic> belts) =>
    italicBelts.any((belt) => !BeltFrequency(belts[belt]).missing);

List<String> additionalBeltKeys(Map<String, dynamic> belts) =>
    belts.keys.where((belt) => !italicBelts.contains(belt)).toList();

enum TraitGroup {
  growth('Forma di crescita'),
  photobiont('Fotobionte'),
  substrate('Substrato');

  const TraitGroup(this.label);
  final String label;
}

enum TraitSymbol {
  crust,
  foliose,
  fruticose,
  scales,
  powder,
  fungus,
  greenAlga,
  cyanofilament,
  cyanococcoid,
  trentepohlia,
  rock,
  bark,
  soil,
  wood,
  leaf,
}

class TraitDefinition {
  const TraitDefinition(this.label, this.original, this.symbol, {this.detail});
  final String label, original;
  final TraitSymbol symbol;
  final String? detail;
}

/// Exact ITALIC codes and translations, from tools/import_italic_ecology.py.
/// The source text fallback is intentionally limited to exact known values.
const growthTraits = <String, TraitDefinition>{
  'Cr': TraitDefinition('Crostoso', 'Crustose', TraitSymbol.crust),
  'Cr.pl': TraitDefinition(
    'Crostoso placodiomorfo',
    'Crustose placodiomorph',
    TraitSymbol.crust,
  ),
  'Cr.end': TraitDefinition(
    'Crostoso endolitico',
    'Crustose endolithic',
    TraitSymbol.crust,
  ),
  'Fol': TraitDefinition('Foglioso', 'Foliose', TraitSymbol.foliose),
  'Fol.b': TraitDefinition(
    'Foglioso a lobi larghi',
    'Foliose, broad lobed',
    TraitSymbol.foliose,
  ),
  'Fol.n': TraitDefinition(
    'Foglioso a lobi stretti',
    'Foliose, narrow lobed',
    TraitSymbol.foliose,
  ),
  'Fol.u': TraitDefinition(
    'Foglioso ombelicato',
    'Foliose, umbilicate',
    TraitSymbol.foliose,
  ),
  'Frut': TraitDefinition('Fruticoso', 'Fruticose', TraitSymbol.fruticose),
  'Frut.f': TraitDefinition(
    'Fruticoso filamentoso',
    'Fruticose filamentous',
    TraitSymbol.fruticose,
  ),
  'Sq': TraitDefinition('Squamuloso', 'Squamulose', TraitSymbol.scales),
  'Lepr': TraitDefinition('Leproso', 'Leprose', TraitSymbol.powder),
  'LF': TraitDefinition(
    'Fungo lichenicolo',
    'Lichenicolous fungus',
    TraitSymbol.fungus,
  ),
  'F': TraitDefinition(
    'Non lichenizzato / non lichenicolo',
    'Non-lichenised and non-lichenicolous (including semilichens)',
    TraitSymbol.fungus,
  ),
};

const photobiontTraits = <String, TraitDefinition>{
  'Ch': TraitDefinition(
    'Alghe verdi',
    'green algae other than Trentepohlia',
    TraitSymbol.greenAlga,
    detail: 'Alghe verdi diverse da Trentepohlia',
  ),
  'Tr': TraitDefinition(
    'Trentepohlia (alga verde)',
    'Trentepohlia',
    TraitSymbol.trentepohlia,
  ),
  'Cy.h': TraitDefinition(
    'Cianobatteri',
    'cyanobacteria, filamentous (e.g. Nostoc, Scytonema)',
    TraitSymbol.cyanofilament,
    detail: 'Cianobatteri filamentosi',
  ),
  'Cy.c': TraitDefinition(
    'Cianobatteri coccoidi',
    'cyanobacteria, coccaceous (e.g. Gloeocapsa)',
    TraitSymbol.cyanococcoid,
  ),
};

const substrateTraits = <String, TraitDefinition>{
  'Sax': TraitDefinition('Roccia', 'rocks', TraitSymbol.rock),
  'Epiph': TraitDefinition('Corteccia', 'bark', TraitSymbol.bark),
  'Lign': TraitDefinition('Legno', 'lignum', TraitSymbol.wood),
  'Terr': TraitDefinition(
    'Suolo, muschi e detriti',
    'soil, terricolous mosses, and plant debris',
    TraitSymbol.soil,
  ),
  'Foliic': TraitDefinition('Foglie', 'leaves', TraitSymbol.leaf),
};

class TaxonTraitIndicator {
  const TaxonTraitIndicator({
    required this.group,
    required this.code,
    required this.sourceCode,
    required this.sourceText,
    this.definition,
  });
  final TraitGroup group;
  final String? code, sourceCode, sourceText;
  final TraitDefinition? definition;
  TraitSymbol? get symbol => definition?.symbol;
  String get label => definition?.label ?? 'Valore originale';
  String get detail =>
      definition?.detail ?? definition?.label ?? 'Valore non classificato';
}

List<TaxonTraitIndicator> taxonTraitIndicators(
  ItalicTaxon taxon,
  TraitGroup group,
) {
  final (field, source, definitions) = switch (group) {
    TraitGroup.growth => ('growthForm', taxon.growthForm, growthTraits),
    TraitGroup.photobiont => ('photobiont', taxon.photobiont, photobiontTraits),
    TraitGroup.substrate => ('substrata', taxon.substrata, substrateTraits),
  };
  final rawCode = taxon.ecologyCodes[field]?.trim() ?? '';
  final rawText = source?.trim() ?? '';
  TaxonTraitIndicator indicator(String? code) => TaxonTraitIndicator(
    group: group,
    code: code,
    sourceCode: rawCode.isEmpty ? null : rawCode,
    sourceText: rawText.isEmpty ? null : rawText,
    definition: definitions[code],
  );
  if (rawCode.isNotEmpty) {
    // Unknown codes remain visible as neutral indicators, not guessed traits.
    final parts = [
      for (final code
          in rawCode
              .split('-')
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty)
              .toSet())
        indicator(code),
    ];
    return parts.isEmpty ? [indicator(rawCode)] : parts;
  }
  if (rawText.isEmpty) return [];
  final normalized = rawText.toLowerCase();
  // One legacy uncoded substrate value combines exactly these imported terms.
  if (group == TraitGroup.substrate &&
      normalized == 'rocks, soil, terricolous mosses, and plant debris') {
    return [indicator('Sax'), indicator('Terr')];
  }
  if (group == TraitGroup.photobiont &&
      normalized ==
          'green algae other than trentepohlia (primary); cyanobacteria, filamentous (secondary, e.g. in cephalodia)') {
    return [indicator('Ch'), indicator('Cy.h')];
  }
  final parts = group == TraitGroup.substrate
      ? normalized.split(';')
      : [normalized];
  final result = <TaxonTraitIndicator>[];
  final seen = <String>{};
  for (final part in parts) {
    final matches = definitions.entries.where(
      (e) => e.value.original.toLowerCase() == part.trim(),
    );
    if (matches.length != 1) return [indicator(null)];
    final code = matches.single.key;
    if (seen.add(code)) result.add(indicator(code));
  }
  return result;
}
