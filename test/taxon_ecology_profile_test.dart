import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:italicapp/data/italic_reference_repository.dart';
import 'package:italicapp/services/taxon_ecology_presentation.dart';
import 'package:italicapp/services/taxon_presentation.dart';
import 'package:italicapp/widgets/taxon_altitude.dart';
import 'package:italicapp/widgets/taxon_summary.dart';

List<ItalicTaxon> catalogue() {
  final raw =
      jsonDecode(File('assets/italic/italic_checklist.json').readAsStringSync())
          as Map;
  return [
    for (final row in raw['taxa'] as List)
      ItalicTaxon.fromMap(Map<String, dynamic>.from(row as Map)),
  ];
}

Widget frame(Widget child, {bool dark = false, double scale = 1}) =>
    MaterialApp(
      theme: dark ? ThemeData.dark() : ThemeData.light(),
      home: Builder(
        builder: (context) => Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: child,
            ),
          ),
        ),
      ),
    );

List<EcologyBandPainter> painters(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((w) => w.painter)
    .whereType<EcologyBandPainter>()
    .toList();

void main() {
  late List<ItalicTaxon> taxa;
  setUpAll(() => taxa = catalogue());

  test(
    'All nine real classes retain the source code, label and unique colour',
    () {
      final theme = ThemeData.light().colorScheme;
      for (var i = 0; i < italicFrequencies.length; i++) {
        final v = BeltFrequency(italicFrequencies[i]);
        expect(v.code, i);
        expect(v.label, italicFrequencyLabels[i]);
        expect(v.absent, i == 0);
        expect(frequencyColor(v, theme), frequencyColors[i]);
      }
      expect(frequencyColors.toSet().length, 9);
      for (final color in frequencyColors) {
        expect((color.computeLuminance() + .05) /
            (rampLabelColor.computeLuminance() + .05), greaterThanOrEqualTo(4.5));
      }
      expect(BeltFrequency(null).missing, true);
      expect(BeltFrequency(' ').absent, false);
      expect(BeltFrequency('unknown').unrecognized, true);
      expect(BeltFrequency('unknown').raw, 'unknown');
      expect(hasBeltProfileData({'Padanian area': 'common'}), true);
      expect(hasBeltProfileData({'Alpine belt': 'absent'}), true);
      expect(additionalBeltKeys({'new unit': 'rare'}), contains('new unit'));
      expect(additionalBeltKeys({}), isNot(contains('Alpine belt')));
    },
  );

  test('Snapshot coverage and trait codes are preserved for every taxon', () {
    expect(taxa.length, 3588);
    expect(taxa.where((t) => hasBeltProfileData(t.belts)).length, 2922);
    final observed = {for (final group in TraitGroup.values) group: <String>{}};
    final fields = {
      TraitGroup.growth: 'growthForm',
      TraitGroup.photobiont: 'photobiont',
      TraitGroup.substrate: 'substrata',
    };
    for (final taxon in taxa) {
      for (final value in taxon.belts.values) {
        expect(BeltFrequency(value).code, isNotNull);
      }
      for (final group in TraitGroup.values) {
        final code = taxon.ecologyCodes[fields[group]];
        if (code == null || code.isEmpty) continue;
        final indicators = taxonTraitIndicators(taxon, group);
        expect(
          indicators.map((i) => i.code),
          code.split('-').toSet().toList(),
          reason: taxon.scientificName,
        );
        for (final indicator in indicators) {
          expect(indicator.sourceCode, code);
          expect(indicator.symbol, isNotNull, reason: '$group: $code');
          observed[group]!.add(indicator.code!);
        }
      }
    }
    expect(observed[TraitGroup.growth], growthTraits.keys.toSet());
    expect(observed[TraitGroup.photobiont], photobiontTraits.keys.toSet());
    expect(observed[TraitGroup.substrate], substrateTraits.keys.toSet());
  });

  test('Unknown, empty and legacy fields never infer traits from a name', () {
    const unknown = ItalicTaxon(
      scientificName: 'Foliose green lichen',
      ecologyCodes: {'growthForm': 'New', 'substrata': 'Sax-New'},
      photobiont: 'possibly absent',
    );
    expect(
      taxonTraitIndicators(unknown, TraitGroup.growth).single.symbol,
      isNull,
    );
    expect(
      taxonTraitIndicators(unknown, TraitGroup.substrate).map((i) => i.symbol),
      [TraitSymbol.rock, null],
    );
    expect(
      taxonTraitIndicators(unknown, TraitGroup.photobiont).single.sourceText,
      'possibly absent',
    );
    expect(
      taxonTraitIndicators(unknown, TraitGroup.photobiont).single.symbol,
      isNull,
    );
    expect(
      taxonTraitIndicators(
        const ItalicTaxon(scientificName: 'Cetraria islandica'),
        TraitGroup.growth,
      ),
      isEmpty,
    );
    expect(
      taxonTraitIndicators(
        const ItalicTaxon(scientificName: 'Legacy', growthForm: 'Crustose'),
        TraitGroup.growth,
      ).single.symbol,
      TraitSymbol.crust,
    );
  });

  for (final dark in [false, true]) {
    testWidgets(
      'Real species profiles change, details and matrix work at 320px (dark=$dark)',
      (tester) async {
        tester.view.physicalSize = const Size(320, 720);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final alpine = taxa.firstWhere(
          (t) => t.scientificName.startsWith('Cetraria islandica '),
        );
        final lowland = taxa.firstWhere(
          (t) => t.scientificName.startsWith('Physcia adscendens '),
        );
        final semantics = tester.ensureSemantics();
        await tester.pumpWidget(
          frame(TaxonAltitude(belts: alpine.belts), dark: dark, scale: 1.25),
        );
        expect(painters(tester).map((p) => p.color), [
          for (final code in [7, 8, 3, 2, 0, 0, 0, 0, 0]) frequencyColors[code],
        ]);
        expect(find.bySemanticsLabel('Alpina: Molto comune'), findsOneWidget);
        semantics.dispose();
        final band = find.byKey(const ValueKey('altitude-band-Alpine belt'));
        await tester.ensureVisible(band);
        await tester.tap(band);
        await tester.pumpAndSettle();
        expect(find.text('Codice ITALIC: 7'), findsOneWidget);
        expect(painters(tester).first.selected, true);
        final close = find.byTooltip('Chiudi dettagli fascia');
        await tester.ensureVisible(close);
        await tester.tap(close);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('altitude-details')), findsNothing);
        final table = find.byKey(const ValueKey('altitude-table-mode'));
        await tester.ensureVisible(table);
        await tester.tap(table);
        await tester.pumpAndSettle();
        expect(tester.widget<DataTable>(find.byType(DataTable)).rows.length, 9);
        await tester.pumpWidget(
          frame(TaxonAltitude(belts: lowland.belts), dark: dark, scale: 1.25),
        );
        await tester.pumpAndSettle();
        expect(painters(tester).map((p) => p.color), [
          for (final code in [3, 4, 4, 5, 8, 5, 8, 7, 6]) frequencyColors[code],
        ]);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'Missing and unknown are distinct; absence is solid; all units are supported',
    (tester) async {
      await tester.pumpWidget(
        frame(
          const TaxonAltitude(
            belts: {'Alpine belt': 'absent', 'Montane belt': 'unclassified'},
          ),
        ),
      );
      expect(painters(tester).map((p) => p.missing),
          [false, true, true, true, true, true, true, true, true]);
      expect(painters(tester).map((p) => p.unknown),
          [false, false, false, true, false, false, false, false, false]);
      expect(painters(tester).first.color, frequencyColors[0]);
      await tester.pumpWidget(
        frame(const TaxonAltitude(belts: {'Padanian area': 'common'})),
      );
      expect(painters(tester).length, 9);
      expect(painters(tester)[5].color, frequencyColors[6]);
      await tester.pumpWidget(
        frame(const TaxonAltitude(belts: {'new unit': 'rare'})),
      );
      expect(painters(tester), isEmpty);
      expect(find.byType(DataTable), findsOneWidget);
      await tester.pumpWidget(frame(const TaxonAltitude(belts: {})));
      expect(
        find.text(
          'Frequenze per fasce ed ecoregioni non disponibili in ITALIC.',
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Ramp geometry, interior text and responsive legend', (tester) async {
    for (final width in [320.0, 1000.0]) {
      tester.view.physicalSize = Size(width, 1200);
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(frame(TaxonAltitude(belts: {
        for (final key in italicBelts) key: 'common',
      }), scale: width == 320 ? 2 : 1));
      await tester.pumpAndSettle();
      final rects = [
        for (final key in italicBelts)
          tester.getRect(find.byKey(ValueKey('altitude-band-$key'))),
      ];
      for (var i = 0; i < rects.length; i++) {
        final label = tester.getRect(find.descendant(
          of: find.byKey(ValueKey('altitude-band-${italicBelts[i]}')),
          matching: find.byType(Text),
        ));
        expect(rects[i].left, closeTo(rects.first.left, .01));
        expect(rects[i].height, closeTo(rects.first.height, .01));
        expect(label.right, lessThanOrEqualTo(
            rects[i].left + rects[i].width * painters(tester)[i].topFraction));
        if (i > 0) {
          expect(rects[i].width, greaterThan(rects[i - 1].width));
          expect(rects[i].top, closeTo(rects[i - 1].bottom, .01));
        }
      }
      final legend = tester.getRect(find.text('Legenda ITALIC'));
      if (width == 320) {
        expect(legend.top, greaterThan(rects.last.bottom));
      } else {
        expect(legend.left, greaterThan(rects.last.right));
      }
      expect(tester.takeException(), isNull);
    }
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets(
    'Grouped vector indicators reveal complete original data and fit a narrow screen',
    (tester) async {
      tester.view.physicalSize = const Size(320, 650);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final dual = taxa.firstWhere(
        (t) => t.ecologyCodes['photobiont'] == 'Ch-Cy.h',
      );
      for (final dark in [false, true]) {
        await tester.pumpWidget(
          frame(TaxonTraitSummary(taxon: dual), dark: dark, scale: 1.4),
        );
        expect(find.text('Alghe verdi'), findsOneWidget);
        expect(find.text('Cianobatteri'), findsOneWidget);
        final indicator = find.byKey(const ValueKey('trait-photobiont-Cy.h'));
        await tester.ensureVisible(indicator);
        await tester.tap(indicator);
        await tester.pumpAndSettle();
        expect(find.text('Codice originale ITALIC: Ch-Cy.h'), findsOneWidget);
        expect(
          find.text('Valore originale: ${dual.photobiont}'),
          findsOneWidget,
        );
        await tester.tap(find.text('Chiudi'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    },
  );
}
