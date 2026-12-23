import 'package:flutter/material.dart';
import '../services/taxon_ecology_presentation.dart';
import '../services/taxon_presentation.dart';
import 'taxon_summary.dart';

/// A discrete ordered palette. Labels and selection marks, not hue alone,
/// communicate the source classes. Absence and missing data have different fills.
const frequencyColors = <Color>[
  Color(0xFF82868D), // confirmed absence
  Color(0xFF7F294C),
  Color(0xFFAD3F45),
  Color(0xFFD26942),
  Color(0xFFE9A048),
  Color(0xFFF3D16C),
  Color(0xFF94C8A2),
  Color(0xFF469F91),
  Color(0xFF12655D),
];

Color frequencyColor(BeltFrequency value, ColorScheme colors) =>
    value.code == null
    ? colors.surfaceContainerHigh
    : frequencyColors[value.code!];

class TaxonAltitude extends StatefulWidget {
  const TaxonAltitude({super.key, required this.belts});
  final Map<String, dynamic> belts;

  @override
  State<TaxonAltitude> createState() => _TaxonAltitudeState();
}

class _TaxonAltitudeState extends State<TaxonAltitude> {
  bool _table = false;
  String? _selected;

  @override
  void didUpdateWidget(covariant TaxonAltitude oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.belts != widget.belts) {
      _table = false;
      _selected = null;
    }
  }

  void _select(String key) =>
      setState(() => _selected = _selected == key ? null : key);

  @override
  Widget build(BuildContext context) {
    final belts = widget.belts;
    final hasProfile = hasMountainData(belts);
    final hasData = belts.values.any((v) => !BeltFrequency(v).missing);
    final table = _table || !hasProfile;
    if (!hasData) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Text(
          'Frequenze per fasce ed ecoregioni non disponibili in ITALIC.',
        ),
      );
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (hasProfile)
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  ChoiceChip(
                    key: const ValueKey('altitude-profile-mode'),
                    label: const Text('Profilo altitudinale'),
                    selected: !table,
                    onSelected: (_) => setState(() {
                      _table = false;
                      _selected = null;
                    }),
                  ),
                  ChoiceChip(
                    key: const ValueKey('altitude-table-mode'),
                    label: const Text('Tabella'),
                    selected: table,
                    onSelected: (_) => setState(() {
                      _table = true;
                      _selected = null;
                    }),
                  ),
                ],
              )
            else
              const Text(
                'Profilo non disponibile: mancano frequenze riconosciute per le fasce montana, subalpina e alpina.',
              ),
            const SizedBox(height: 12),
            if (table) ...[
              BeltFrequencyMatrix(belts: belts),
            ] else ...[
              Text(
                'Profilo schematico delle fasce montane',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const Text(
                'Fasce ordinate, senza quote o percentuali stimate. Tocca una fascia per i dettagli.',
              ),
              const SizedBox(height: 12),
              for (var i = 0; i < mountainBelts.length; i++)
                _band(context, i, mountainBelts[i]),
              if (_selected != null && mountainBelts.contains(_selected))
                _details(context, _selected!),
              const SizedBox(height: 12),
              _legend(context),
              const Divider(height: 28),
              Text(
                'Altre fasce ed ecoregioni',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const Text(
                'Unità geografiche o climatiche, non ordinate sullo stesso gradiente montano.',
              ),
              for (final key in otherBeltKeys(belts)) ...[
                _other(context, key),
                if (_selected == key) _details(context, key),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _band(BuildContext context, int index, String key) {
    final value = BeltFrequency(widget.belts[key]);
    final selected = _selected == key;
    final colors = Theme.of(context).colorScheme;
    final label = beltLabels[key] ?? key;
    return Semantics(
      label: '$label: ${value.label}',
      button: true,
      selected: selected,
      onTap: () => _select(key),
      excludeSemantics: true,
      child: Material(
        color: selected ? colors.primaryContainer : colors.surface,
        child: InkWell(
          key: ValueKey('altitude-band-$key'),
          onTap: () => _select(key),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  flex: 5,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 66),
                    child: CustomPaint(
                      painter: MountainBandPainter(
                        index: index,
                        color: frequencyColor(value, colors),
                        outline: colors.outline,
                        missing: value.code == null,
                        selected: selected,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 6,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        Text(
                          value.label,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ),
                Icon(
                  selected ? Icons.expand_less : Icons.expand_more,
                  size: 18,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _other(BuildContext context, String key) {
    final value = BeltFrequency(widget.belts[key]);
    final label = beltLabels[key] ?? key;
    return ListTile(
      key: ValueKey('altitude-other-$key'),
      contentPadding: EdgeInsets.zero,
      minVerticalPadding: 8,
      leading: _FrequencySwatch(value: value),
      title: Text(label),
      subtitle: Text(value.label),
      selected: _selected == key,
      trailing: Icon(_selected == key ? Icons.expand_less : Icons.expand_more),
      onTap: () => _select(key),
    );
  }

  Widget _details(BuildContext context, String key) {
    final value = BeltFrequency(widget.belts[key]);
    final colors = Theme.of(context).colorScheme;
    return Container(
      key: const ValueKey('altitude-details'),
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.fromLTRB(12, 4, 4, 12),
      decoration: BoxDecoration(
        color: colors.secondaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  beltLabels[key] ?? key,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              IconButton(
                tooltip: 'Chiudi dettagli fascia',
                onPressed: () => setState(() => _selected = null),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          Text(value.label),
          if (value.code != null) Text('Codice ITALIC: ${value.code}'),
          Text('Fascia originale: $key'),
          if (!value.missing) SelectableText('Valore originale: ${value.raw}'),
        ],
      ),
    );
  }

  Widget _legend(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('Legenda ITALIC', style: Theme.of(context).textTheme.titleSmall),
      const SizedBox(height: 6),
      Wrap(
        spacing: 12,
        runSpacing: 8,
        children: [
          for (final frequency in [...italicFrequencies, null, '?'])
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _FrequencySwatch(value: BeltFrequency(frequency), size: 14),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    BeltFrequency(frequency).label,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ],
            ),
        ],
      ),
    ],
  );
}

class _FrequencySwatch extends StatelessWidget {
  const _FrequencySwatch({required this.value, this.size = 23});
  final BeltFrequency value;
  final double size;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _SwatchPainter(
          color: frequencyColor(value, colors),
          outline: colors.outline,
          hatched: value.code == null,
        ),
      ),
    );
  }
}

void _hatch(Canvas canvas, Rect rect, Path shape, Color color) {
  canvas.save();
  canvas.clipPath(shape);
  final paint = Paint()
    ..color = color
    ..strokeWidth = 1;
  for (double x = rect.left - rect.height; x < rect.right; x += 8) {
    canvas.drawLine(
      Offset(x, rect.bottom),
      Offset(x + rect.height, rect.top),
      paint,
    );
  }
  canvas.restore();
}

class _SwatchPainter extends CustomPainter {
  const _SwatchPainter({
    required this.color,
    required this.outline,
    required this.hatched,
  });
  final Color color, outline;
  final bool hatched;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final shape = Path()
      ..addRRect(
        RRect.fromRectAndRadius(rect.deflate(.6), const Radius.circular(3)),
      );
    canvas.drawPath(shape, Paint()..color = color);
    if (hatched) _hatch(canvas, rect, shape, outline);
    canvas.drawPath(
      shape,
      Paint()
        ..color = outline
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(covariant _SwatchPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.outline != outline ||
      oldDelegate.hatched != hatched;
}

/// Three adjacent polygon slices form a continuous mountain silhouette.
/// Each is rendered in its own accessible touch row, without fixed text height.
class MountainBandPainter extends CustomPainter {
  const MountainBandPainter({
    required this.index,
    required this.color,
    required this.outline,
    required this.missing,
    required this.selected,
  });
  final int index;
  final Color color, outline;
  final bool missing, selected;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final path = Path();
    switch (index) {
      case 0:
        path
          ..moveTo(w * .50, h * .04)
          ..lineTo(w * .60, h * .37)
          ..lineTo(w * .64, h * .30)
          ..lineTo(w * .75, h)
          ..lineTo(w * .27, h)
          ..lineTo(w * .40, h * .42)
          ..close();
      case 1:
        path
          ..moveTo(w * .27, 0)
          ..lineTo(w * .75, 0)
          ..lineTo(w * .84, h * .52)
          ..lineTo(w * .88, h)
          ..lineTo(w * .12, h)
          ..lineTo(w * .21, h * .44)
          ..close();
      default:
        path
          ..moveTo(w * .12, 0)
          ..lineTo(w * .88, 0)
          ..lineTo(w * .98, h)
          ..lineTo(w * .02, h)
          ..close();
    }
    canvas.drawPath(path, Paint()..color = color);
    if (missing) _hatch(canvas, Offset.zero & size, path, outline);
    canvas.drawPath(
      path,
      Paint()
        ..color = outline
        ..strokeWidth = selected ? 2 : 1
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(covariant MountainBandPainter oldDelegate) =>
      oldDelegate.index != index ||
      oldDelegate.color != color ||
      oldDelegate.outline != outline ||
      oldDelegate.missing != missing ||
      oldDelegate.selected != selected;
}
