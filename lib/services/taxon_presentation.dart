import 'ecological_compatibility_engine.dart';

/// ITALIC descriptions use literal "Spot tests:" and "Chemistry:" markers.
/// Unrecognised introductions are kept under the original description label.
List<({String title, String text})> descriptionSections(String? source) {
  final raw = source?.trim() ?? '';
  if (raw.isEmpty) return [];
  final markers = RegExp(r'\b(?:Spot tests?|Chemistry):', caseSensitive: false)
      .allMatches(raw).toList();
  final result = <({String title, String text})>[];
  final first = markers.isEmpty ? raw.length : markers.first.start;
  final intro = raw.substring(0, first).trim();
  if (intro.isNotEmpty) {
    final morphology = RegExp(r'^(?:Thallus|Primary thallus)\b',
        caseSensitive: false).hasMatch(intro);
    result.add((title: morphology ? 'Morfologia' : 'Descrizione originale', text: intro));
  }
  for (var i = 0; i < markers.length; i++) {
    final mark = markers[i];
    final end = i + 1 == markers.length ? raw.length : markers[i + 1].start;
    result.add((title: mark.group(0)!.toLowerCase().startsWith('spot')
        ? 'Spot test' : 'Chimica', text: raw.substring(mark.start, end).trim()));
  }
  return result;
}

/// The snapshot stores region abbreviations followed by parenthesised
/// author/year citations. Mask citation contents before looking for codes:
/// an abbreviation inside a citation must never become another region.
Map<String, List<String>> regionalReferences(String raw) {
  final codes = {
    for (final entry in EcologicalCompatibilityEngine.regionCodes.entries)
      entry.value: entry.key,
    'VG': 'Friuli-Venezia Giulia',
  };
  final masked = StringBuffer();
  var depth = 0;
  for (var i = 0; i < raw.length; i++) {
    final ch = raw[i];
    if (ch == '(') depth++;
    masked.write(depth > 0 ? ' ' : ch);
    if (ch == ')' && depth > 0) depth--;
  }
  // An unbalanced citation cannot be reliably associated.
  if (depth != 0) return {};
  final outside = masked.toString();
  final pattern = RegExp(
    r'(?:^|[,.;]\s*|\b[NCSncs]\s*[-.]\s*)(' +
        codes.keys.map(RegExp.escape).join('|') + r')(?=\s|[,.;]|$)',
  );
  final matches = pattern.allMatches(outside).toList();
  final result = <String, List<String>>{};
  for (var i = 0; i < matches.length; i++) {
    final match = matches[i];
    final code = match.group(1)!;
    final start = match.end - code.length;
    var end = i + 1 < matches.length ? matches[i + 1].start : raw.length;
    // Macro-area markers between records belong to the next record.
    final suffix = RegExp(r'\s*[.;,]?\s*[NCSncs]\s*[-.]\s*$')
        .firstMatch(outside.substring(start, end));
    if (suffix != null) end = start + suffix.start;
    final detail = raw.substring(start, end).trim();
    result.putIfAbsent(codes[code]!, () => []).add(detail);
  }
  return result;
}

/// Source order: tools/import_italic_ecology.py (ecology2 integer coding).
const italicFrequencies = [
  'absent', 'extremely rare', 'very rare', 'rare', 'rather rare',
  'rather common', 'common', 'very common', 'extremely common',
];
const italicFrequencyLabels = [
  'Assente', 'Estremamente rara', 'Molto rara', 'Rara', 'Piuttosto rara',
  'Piuttosto comune', 'Comune', 'Molto comune', 'Estremamente comune',
];
const italicBelts = [
  'Alpine belt', 'Subalpine belt', 'Oromediterranean belt', 'Montane belt',
  'Submediterranean belt', 'Padanian area', 'Humid submediterranean belt',
  'Humid mediterranean belt', 'Dry mediterranean belt',
];
