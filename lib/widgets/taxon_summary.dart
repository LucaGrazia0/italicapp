import 'package:flutter/material.dart';
import '../data/italic_reference_repository.dart';
import '../services/taxon_presentation.dart';
import '../services/taxon_ecology_presentation.dart';

class TaxonTraitSummary extends StatelessWidget {
  const TaxonTraitSummary({super.key, required this.taxon});
  final ItalicTaxon taxon;

  @override
  Widget build(BuildContext context) {
    final groups = {
      for (final group in TraitGroup.values)
        group: taxonTraitIndicators(taxon, group),
    };
    if (groups.values.every((values) => values.isEmpty)) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final entry in groups.entries)
            if (entry.value.isNotEmpty) ...[
              Text(
                entry.key.label,
                style: Theme.of(context).textTheme.labelMedium,
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final trait in entry.value) _traitChip(context, trait),
                ],
              ),
              const SizedBox(height: 8),
            ],
        ],
      ),
    );
  }

  Widget _traitChip(BuildContext context, TaxonTraitIndicator trait) {
    final colors = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final color = switch (trait.symbol) {
      TraitSymbol.greenAlga || TraitSymbol.trentepohlia =>
        dark ? Colors.lightGreen.shade300 : Colors.green.shade800,
      TraitSymbol.cyanofilament || TraitSymbol.cyanococcoid =>
        dark ? Colors.lightBlue.shade200 : Colors.blue.shade800,
      _ => colors.onSurfaceVariant,
    };
    return Tooltip(
      message: '${trait.group.label}: ${trait.detail}',
      child: ActionChip(
        key: ValueKey('trait-${trait.group.name}-${trait.code ?? "original"}'),
        avatar: trait.symbol == null
            ? null
            : SizedBox.square(
                dimension: 24,
                child: CustomPaint(
                  painter: TraitSymbolPainter(trait.symbol!, color),
                ),
              ),
        label: Text(trait.label),
        onPressed: () => showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(trait.group.label),
            content: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    trait.detail,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  if (trait.code != null) Text('Codice: ${trait.code}'),
                  if (trait.sourceCode != null)
                    Text('Codice originale ITALIC: ${trait.sourceCode}'),
                  if (trait.sourceText != null)
                    SelectableText('Valore originale: ${trait.sourceText}')
                  else if (trait.definition != null)
                    Text('Denominazione ITALIC: ${trait.definition!.original}'),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Chiudi'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Vector silhouettes, drawn locally. The source mapping is kept in the service.
class TraitSymbolPainter extends CustomPainter {
  const TraitSymbolPainter(this.symbol, this.color);
  final TraitSymbol symbol;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.65
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()..color = color;
    void line(double x1, double y1, double x2, double y2) =>
        canvas.drawLine(Offset(x1, y1), Offset(x2, y2), stroke);
    void circle(double x, double y, double r, {bool solid = false}) =>
        canvas.drawCircle(Offset(x, y), r, solid ? fill : stroke);
    void shape(List<Offset> points) {
      final path = Path()..addPolygon(points, true);
      canvas.drawPath(path, stroke);
    }

    void oval(double x, double y, double w, double h) => canvas.drawOval(
      Rect.fromCenter(center: Offset(x, y), width: w, height: h),
      stroke,
    );
    switch (symbol) {
      case TraitSymbol.crust:
        shape(const [
          Offset(2, 8),
          Offset(7, 4),
          Offset(13, 6),
          Offset(19, 3),
          Offset(22, 10),
          Offset(20, 19),
          Offset(13, 21),
          Offset(6, 18),
          Offset(2, 15),
        ]);
        line(7, 4, 8, 12);
        line(2, 15, 8, 12);
        line(8, 12, 14, 14);
        line(13, 6, 14, 14);
        line(14, 14, 20, 19);
        line(14, 14, 22, 10);
      case TraitSymbol.foliose:
        final lobes = Path()
          ..moveTo(12, 12)
          ..cubicTo(1, 13, 1, 4, 8, 5)
          ..cubicTo(9, -1, 17, 1, 16, 8)
          ..cubicTo(23, 3, 26, 13, 19, 14)
          ..cubicTo(24, 21, 14, 25, 12, 17)
          ..cubicTo(5, 25, 0, 17, 12, 12)
          ..close();
        canvas.drawPath(lobes, stroke);
      case TraitSymbol.fruticose:
        line(12, 22, 12, 10);
        line(12, 14, 5, 8);
        line(5, 8, 3, 3);
        line(5, 8, 8, 3);
        line(12, 10, 15, 4);
        line(15, 4, 14, 1);
        line(15, 4, 19, 2);
        line(12, 17, 21, 10);
        line(21, 10, 20, 5);
        line(21, 10, 23, 7);
      case TraitSymbol.scales:
        for (final (x, y) in [
          (7.0, 7.0),
          (16.0, 6.0),
          (12.0, 13.0),
          (5.0, 17.0),
          (19.0, 17.0),
        ]) {
          oval(x, y, 8, 5);
        }
      case TraitSymbol.powder:
        for (final (x, y, r) in [
          (5.0, 5.0, 1.2),
          (13.0, 4.0, 1.6),
          (19.0, 7.0, 1.1),
          (8.0, 12.0, 2.0),
          (16.0, 13.0, 1.2),
          (3.0, 17.0, 1.3),
          (12.0, 20.0, 1.4),
          (21.0, 18.0, 1.8),
        ]) {
          circle(x, y, r, solid: true);
        }
      case TraitSymbol.fungus:
        line(12, 22, 12, 4);
        line(12, 10, 4, 4);
        line(12, 15, 21, 7);
        line(12, 18, 5, 15);
        circle(4, 4, 1.5);
        circle(21, 7, 1.5);
      case TraitSymbol.greenAlga:
        circle(8, 8, 4);
        circle(16, 15, 5);
        circle(8, 8, 1.3, solid: true);
        circle(16, 15, 1.6, solid: true);
      case TraitSymbol.trentepohlia:
      case TraitSymbol.cyanofilament:
        for (final (x, y) in [
          (4.0, 18.0),
          (8.0, 14.0),
          (12.0, 10.0),
          (17.0, 10.0),
          (21.0, 5.0),
        ]) {
          circle(x, y, 2.6, solid: symbol == TraitSymbol.cyanofilament);
        }
        if (symbol == TraitSymbol.trentepohlia) {
          circle(12, 5, 2.2);
          circle(16, 2.8, 1.7);
        }
      case TraitSymbol.cyanococcoid:
        for (final (x, y) in [
          (8.0, 5.0),
          (15.0, 6.0),
          (5.0, 12.0),
          (12.0, 12.0),
          (19.0, 13.0),
          (9.0, 19.0),
          (16.0, 19.0),
        ]) {
          circle(x, y, 2.4, solid: true);
        }
      case TraitSymbol.rock:
        shape(const [
          Offset(2, 19),
          Offset(4, 11),
          Offset(11, 3),
          Offset(19, 7),
          Offset(22, 19),
        ]);
        line(11, 3, 13, 13);
        line(13, 13, 22, 19);
      case TraitSymbol.bark:
        shape(const [
          Offset(5, 22),
          Offset(7, 2),
          Offset(17, 2),
          Offset(19, 22),
        ]);
        line(10, 4, 10, 19);
        line(14, 6, 14, 16);
        line(16, 17, 17, 21);
      case TraitSymbol.soil:
        line(2, 10, 22, 10);
        line(2, 16, 22, 16);
        line(2, 21, 22, 21);
        line(12, 10, 12, 3);
        line(12, 7, 8, 4);
        line(12, 6, 16, 2);
        circle(6, 13, .8, solid: true);
        circle(17, 19, .8, solid: true);
      case TraitSymbol.wood:
        oval(7, 11, 9, 15);
        oval(7, 11, 4, 8);
        line(7, 3.5, 19, 3.5);
        line(7, 18.5, 19, 18.5);
        canvas.drawArc(
          const Rect.fromLTWH(14.5, 3.5, 9, 15),
          -1.57,
          3.14,
          false,
          stroke,
        );
      case TraitSymbol.leaf:
        final leaf = Path()
          ..moveTo(3, 21)
          ..quadraticBezierTo(1, 3, 21, 2)
          ..quadraticBezierTo(24, 22, 3, 21)
          ..close();
        canvas.drawPath(leaf, stroke);
        line(3, 21, 20, 3);
        line(10, 14, 9, 8);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant TraitSymbolPainter oldDelegate) =>
      oldDelegate.symbol != symbol || oldDelegate.color != color;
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
                  child: SelectableText(
                    detail.contains('(')
                        ? detail
                        : '$detail — riferimenti bibliografici non disponibili',
                  ),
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
    final rows = [
      ...italicBelts,
      ...belts.keys.where((k) => !italicBelts.contains(k)),
    ];
    final colors = Theme.of(context).colorScheme;
    final textScale = MediaQuery.textScalerOf(
      context,
    ).scale(1).clamp(1.0, 3.0).toDouble();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Scorri orizzontalmente per consultare le nove categorie ITALIC. ✓ = categoria riportata; — = dato non disponibile. I valori non riconosciuti sono riportati senza associazione.',
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            columnSpacing: 12,
            horizontalMargin: 8,
            headingRowHeight: 65 * textScale,
            columns: [
              const DataColumn(label: Text('Fascia / ecoregione')),
              for (var i = 0; i < italicFrequencies.length; i++)
                DataColumn(
                  label: Tooltip(
                    message: italicFrequencies[i],
                    child: SizedBox(
                      width: 92 * textScale,
                      child: Text(
                        italicFrequencyLabels[i],
                        textAlign: TextAlign.center,
                        softWrap: true,
                      ),
                    ),
                  ),
                ),
              const DataColumn(label: Text('Valore ITALIC')),
            ],
            rows: [
              for (final row in rows)
                DataRow(
                  cells: [
                    DataCell(
                      Tooltip(
                        message: row,
                        child: Text(beltLabels[row] ?? row),
                      ),
                    ),
                    for (final frequency in italicFrequencies)
                      DataCell(
                        Center(
                          child:
                              belts[row]?.toString().trim().toLowerCase() ==
                                  frequency
                              ? Semantics(
                                  label: '$row: $frequency',
                                  child: Container(
                                    padding: const EdgeInsets.all(6),
                                    decoration: BoxDecoration(
                                      color: colors.primaryContainer,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Icon(
                                      Icons.check,
                                      color: colors.onPrimaryContainer,
                                      size: 19,
                                    ),
                                  ),
                                )
                              : const SizedBox.shrink(),
                        ),
                      ),
                    DataCell(
                      Text(
                        belts[row]?.toString().trim().isNotEmpty == true
                            ? belts[row].toString()
                            : '—',
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }
}
