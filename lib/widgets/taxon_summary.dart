import 'package:flutter/material.dart';
import '../data/italic_reference_repository.dart';
import '../services/taxon_presentation.dart';

class TaxonTraitSummary extends StatelessWidget {
  const TaxonTraitSummary({super.key, required this.taxon});
  final ItalicTaxon taxon;

  @override
  Widget build(BuildContext context) {
    final growth = taxon.ecologyCodes['growthForm'] ?? '';
    final photobionts = (taxon.ecologyCodes['photobiont'] ?? '').split('-');
    final substrates = (taxon.ecologyCodes['substrata'] ?? '').split('-');
    final growthOptions = <String, (IconData, String)>{
      'Cr': (Icons.grain, 'Crostoso'),
      'Cr.pl': (Icons.grain, 'Crostoso placodiomorfo'),
      'Cr.end': (Icons.grain, 'Crostoso endolitico'),
      'Fol': (Icons.eco, 'Foglioso'),
      'Fol.b': (Icons.eco, 'Foglioso a lobi larghi'),
      'Fol.n': (Icons.eco, 'Foglioso a lobi stretti'),
      'Fol.u': (Icons.eco, 'Foglioso ombelicato'),
      'Frut': (Icons.account_tree, 'Fruticoso'),
      'Frut.f': (Icons.account_tree, 'Fruticoso filamentoso'),
      'Sq': (Icons.layers, 'Squamuloso'),
      'Lepr': (Icons.blur_on, 'Leproso'),
      'LF': (Icons.hub, 'Fungo lichenicolo'),
      'F': (Icons.hub, 'Non lichenizzato / non lichenicolo'),
    };
    final substrateOptions = <String, (IconData, String)>{
      'Sax': (Icons.terrain, 'Roccia'),
      'Epiph': (Icons.park, 'Corteccia'),
      'Lign': (Icons.forest, 'Legno'),
      'Terr': (Icons.grass, 'Suolo, muschi e detriti'),
      'Foliic': (Icons.eco_outlined, 'Foglie'),
    };
    Widget chip(IconData icon, String label, String tooltip, [Color? color]) =>
        Tooltip(message: tooltip, child: Chip(
          avatar: Icon(icon, size: 19, color: color),
          label: Text(label),
        ));
    final growthOption = growthOptions[growth];
    final children = <Widget>[
      if (growthOption != null)
        chip(growthOption.$1, growthOption.$2, 'Forma di crescita: ${taxon.growthForm ?? growthOption.$2}'),
      for (final code in photobionts.toSet())
        if (code == 'Ch' || code == 'Tr')
          chip(Icons.circle, code == 'Tr' ? 'Trentepohlia (alga verde)' : 'Alghe verdi',
            'Fotobionte: ${taxon.photobiont}', Colors.green.shade700)
        else if (code == 'Cy.h' || code == 'Cy.c')
          chip(Icons.circle, 'Cianobatteri', 'Fotobionte: ${taxon.photobiont}', Colors.blue.shade600),
      for (final code in substrates.toSet())
        if (substrateOptions[code] case final option?)
          chip(option.$1, option.$2, 'Substrato: ${option.$2}'),
    ];
    return children.isEmpty ? const SizedBox.shrink() : Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Wrap(spacing: 8, runSpacing: 4, children: children),
    );
  }
}

class RegionalDistribution extends StatelessWidget {
  const RegionalDistribution({super.key, required this.source});
  final String source;
  @override
  Widget build(BuildContext context) {
    final regions = regionalReferences(source);
    if (regions.isEmpty) return SelectableText(source);
    return Column(
      children: [
        for (final region in regions.entries)
          ExpansionTile(
            key: ValueKey('region-${region.key}'),
            title: Text(region.key),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final detail in region.value)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: SelectableText(detail.contains('(')
                      ? detail : '$detail — riferimenti bibliografici non disponibili'),
                ),
            ],
          ),
        ExpansionTile(
          title: const Text('Distribuzione originale ITALIC'),
          childrenPadding: const EdgeInsets.all(12),
          children: [SelectableText(source)],
        ),
      ],
    );
  }
}

class BeltFrequencyMatrix extends StatelessWidget {
  const BeltFrequencyMatrix({super.key, required this.belts});
  final Map<String, dynamic> belts;
  @override
  Widget build(BuildContext context) {
    final rows = [...italicBelts, ...belts.keys.where((k) => !italicBelts.contains(k))];
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Scorri orizzontalmente per consultare le nove categorie ITALIC. ✓ = categoria riportata; — = dato non disponibile.'),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            columnSpacing: 12,
            horizontalMargin: 8,
            headingRowHeight: 65,
            columns: [
              const DataColumn(label: Text('Fascia / ecoregione')),
              for (var i = 0; i < italicFrequencies.length; i++)
                DataColumn(label: Tooltip(message: italicFrequencies[i],
                  child: SizedBox(width: 76, child: Text(italicFrequencyLabels[i], textAlign: TextAlign.center, softWrap: true)))),
              const DataColumn(label: Text('Valore ITALIC')),
            ],
            rows: [
              for (final row in rows)
                DataRow(cells: [
                  DataCell(Text(row)),
                  for (final frequency in italicFrequencies)
                    DataCell(Center(child: belts[row]?.toString().trim().toLowerCase() == frequency
                      ? Semantics(label: '$row: $frequency', child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(color: colors.primaryContainer, borderRadius: BorderRadius.circular(6)),
                          child: Icon(Icons.check, color: colors.onPrimaryContainer, size: 19)))
                      : const SizedBox.shrink())),
                  DataCell(Text(belts[row]?.toString().trim().isNotEmpty == true ? belts[row].toString() : '—')),
                ]),
            ],
          ),
        ),
      ],
    );
  }
}
