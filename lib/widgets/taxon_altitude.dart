import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../services/taxon_ecology_presentation.dart';
import '../services/taxon_presentation.dart';
import 'taxon_summary.dart';

/// Discrete ITALIC source classes, not interpolated measurements.
const frequencyColors = <Color>[
  Color(0xFFDADADA), // confirmed absence
  Color(0xFFE65D52),
  Color(0xFFF47C62),
  Color(0xFFF6A064),
  Color(0xFFF9C26A),
  Color(0xFFF3DB67),
  Color(0xFFC5DE65),
  Color(0xFF8BCB63),
  Color(0xFF55A84D),
];

const rampLabelColor = Color(0xFF152018);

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

  Future<void> _select(String key) async {
    setState(() => _selected = key);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: _details(context, key),
        ),
      ),
    );
    if (mounted && _selected == key) setState(() => _selected = null);
  }

  @override
  Widget build(BuildContext context) {
    final belts = widget.belts;
    final hasProfile = hasBeltProfileData(belts);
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
                    label: const Text('Profilo ecologico'),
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
                'Profilo non disponibile: mancano valori per le nove fasce ITALIC.',
              ),
            const SizedBox(height: 12),
            if (table) ...[
              BeltFrequencyMatrix(belts: belts),
            ] else ...[
              const Text(
                'Ordine ITALIC; non rappresenta quote o un gradiente continuo. Tocca una fascia per i dettagli.',
              ),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, constraints) {
                  if (constraints.maxWidth >= 600) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 2, child: _ramp(context)),
                        const SizedBox(width: 20),
                        Expanded(child: _legend(context)),
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _ramp(context),
                      const SizedBox(height: 16),
                      _legend(context),
                    ],
                  );
                },
              ),
              if (additionalBeltKeys(belts).isNotEmpty) ...[
                const Divider(height: 28),
                Text(
                  'Altre unità originali',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                for (final key in additionalBeltKeys(belts))
                  _other(context, key),
              ],
            ],
          ],
        ),
      ),
    );
  }

  String _bandLabel(String key) {
    final value = BeltFrequency(widget.belts[key]);
    final label = beltLabels[key] ?? key;
    if (value.missing) return '$label —';
    if (value.unrecognized) return '$label ?';
    return label;
  }

  Widget _ramp(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final style = DefaultTextStyle.of(context).style.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w700,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        const padding = 10.0;
        TextPainter measure(String text) => TextPainter(
          text: TextSpan(text: text, style: style),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        );
        final first = measure(_bandLabel(italicBelts.first))..layout();
        // Keep a readable apex rather than clipping the first name.
        final start = math.min(
          width * .75,
          math.max(width * .24, first.width + 2 * padding),
        );
        first.dispose();
        final rise = (width - start) / italicBelts.length;
        var height = 48.0;
        for (var i = 0; i < italicBelts.length; i++) {
          final painter = measure(_bandLabel(italicBelts[i]))
            ..layout(maxWidth: math.max(1.0, start + rise * i - 2 * padding));
          height = math.max(height, painter.height + 2 * padding + 2);
          painter.dispose();
        }
        // Every band has equal height; only the outline widens geometrically.
        return Column(
          key: const ValueKey('ecology-ramp'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < italicBelts.length; i++)
              _band(
                context,
                italicBelts[i],
                top: start + rise * i,
                bottom: start + rise * (i + 1),
                height: height,
                style: style,
                colors: colors,
              ),
          ],
        );
      },
    );
  }

  Widget _band(
    BuildContext context,
    String key, {
    required double top,
    required double bottom,
    required double height,
    required TextStyle style,
    required ColorScheme colors,
  }) {
    final value = BeltFrequency(widget.belts[key]);
    final selected = _selected == key;
    final label = beltLabels[key] ?? key;
    final fraction = top / bottom;
    final ink = value.code == null ? colors.onSurface : rampLabelColor;
    return SizedBox(
      width: bottom,
      height: height,
      child: ClipPath(
        clipper: _RampClipper(fraction),
        child: Semantics(
          label: '$label: ${value.label}',
          button: true,
          selected: selected,
          onTap: () => _select(key),
          excludeSemantics: true,
          child: CustomPaint(
            painter: EcologyBandPainter(
              topFraction: fraction,
              color: frequencyColor(value, colors),
              outline: ink,
              missing: value.code == null,
              unknown: value.unrecognized,
              selected: selected,
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                key: ValueKey('altitude-band-$key'),
                onTap: () => _select(key),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: SizedBox(
                    width: top,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Text(
                        _bandLabel(key),
                        style: style.copyWith(color: ink),
                        textAlign: TextAlign.left,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _other(BuildContext context, String key) {
    final value = BeltFrequency(widget.belts[key]);
    return ListTile(
      key: ValueKey('altitude-other-$key'),
      contentPadding: EdgeInsets.zero,
      leading: _FrequencySwatch(value: value),
      title: Text(key),
      subtitle: Text(value.label),
      onTap: () => _select(key),
    );
  }

  Widget _details(BuildContext context, String key) {
    final value = BeltFrequency(widget.belts[key]);
    return Column(
      key: const ValueKey('altitude-details'),
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                beltLabels[key] ?? key,
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            IconButton(
              tooltip: 'Chiudi dettagli fascia',
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close),
            ),
          ],
        ),
        Text(value.label),
        if (value.code != null) Text('Codice ITALIC: ${value.code}'),
        Text('Fascia originale: $key'),
        if (!value.missing) SelectableText('Valore originale: ${value.raw}'),
      ],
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
          for (final frequency in [...italicFrequencies.reversed, null, '?'])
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
          unknown: value.unrecognized,
        ),
      ),
    );
  }
}

void _hatch(Canvas canvas, Rect rect, Path shape, Color color,
    {bool unknown = false}) {
  canvas.save();
  canvas.clipPath(shape);
  final paint = Paint()
    ..color = color
    ..strokeWidth = 1;
  for (double x = rect.left - rect.height; x < rect.right; x += 8) {
    canvas.drawLine(
      Offset(x, unknown ? rect.top : rect.bottom),
      Offset(x + rect.height, unknown ? rect.bottom : rect.top),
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
    required this.unknown,
  });
  final Color color, outline;
  final bool hatched, unknown;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final shape = Path()
      ..addRRect(
        RRect.fromRectAndRadius(rect.deflate(.6), const Radius.circular(3)),
      );
    canvas.drawPath(shape, Paint()..color = color);
    if (hatched) _hatch(canvas, rect, shape, outline, unknown: unknown);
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
      oldDelegate.hatched != hatched ||
      oldDelegate.unknown != unknown;
}

Path _rampPath(Size size, double topFraction) => Path()
  ..moveTo(0, 0)
  ..lineTo(size.width * topFraction, 0)
  ..lineTo(size.width, size.height)
  ..lineTo(0, size.height)
  ..close();

class _RampClipper extends CustomClipper<Path> {
  const _RampClipper(this.topFraction);
  final double topFraction;
  @override
  Path getClip(Size size) => _rampPath(size, topFraction);
  @override
  bool shouldReclip(covariant _RampClipper oldClipper) =>
      oldClipper.topFraction != topFraction;
}

/// Adjacent equal-height trapezoids make one left-aligned schematic ramp.
/// Width is a layout convention, unrelated to altitude or frequency.
class EcologyBandPainter extends CustomPainter {
  const EcologyBandPainter({
    required this.topFraction,
    required this.color,
    required this.outline,
    required this.missing,
    required this.unknown,
    required this.selected,
  });
  final double topFraction;
  final Color color, outline;
  final bool missing, unknown, selected;

  @override
  void paint(Canvas canvas, Size size) {
    final path = _rampPath(size, topFraction);
    canvas.drawPath(path, Paint()..color = color);
    if (missing) {
      _hatch(canvas, Offset.zero & size, path,
          outline.withValues(alpha: .24), unknown: unknown);
    }
    canvas.drawLine(
      Offset(0, size.height - .65),
      Offset(size.width, size.height - .65),
      Paint()
        ..color = Colors.white
        ..strokeWidth = 1.3,
    );
    if (selected) {
      canvas.drawPath(
        path,
        Paint()
          ..color = outline
          ..strokeWidth = 5
          ..style = PaintingStyle.stroke,
      );
    }
  }

  @override
  bool shouldRepaint(covariant EcologyBandPainter oldDelegate) =>
      oldDelegate.topFraction != topFraction ||
      oldDelegate.color != color ||
      oldDelegate.outline != outline ||
      oldDelegate.missing != missing ||
      oldDelegate.unknown != unknown ||
      oldDelegate.selected != selected;
}
