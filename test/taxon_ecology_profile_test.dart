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

List<MountainBandPainter> painters(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((w) => w.painter)
    .whereType<MountainBandPainter>()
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
      expect(BeltFrequency(null).missing, true);
      expect(BeltFrequency(' ').absent, false);
      expect(BeltFrequency('unknown').unrecognized, true);
      expect(BeltFrequency('unknown').raw, 'unknown');
      expect(hasMountainData({'Padanian area': 'common'}), false);
      expect(hasMountainData({'Alpine belt': 'absent'}), true);
      expect(otherBeltKeys({'new unit': 'rare'}), contains('new unit'));
      expect(otherBeltKeys({}), isNot(contains('Alpine belt')));
    },
  );

  test('Snapshot coverage and trait codes are preserved for every taxon', () {
    expect(taxa.length, 3588);
    expect(taxa.where((t) => hasMountainData(t.belts)).length, 2922);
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
        addTearDown(semantics.dispose);
        await tester.pumpWidget(
          frame(TaxonAltitude(belts: alpine.belts), dark: dark, scale: 1.25),
        );
        expect(painters(tester).map((p) => p.color), [
          frequencyColors[7],
          frequencyColors[8],
          frequencyColors[2],
        ]);
        expect(find.bySemanticsLabel('Alpina: Molto comune'), findsOneWidget);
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
          frequencyColors[3],
          frequencyColors[4],
          frequencyColors[5],
        ]);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'Missing is hatched, absent is solid; non-mountain data falls back to matrix',
    (tester) async {
      await tester.pumpWidget(
        frame(
          const TaxonAltitude(
            belts: {'Alpine belt': 'absent', 'Montane belt': 'unclassified'},
          ),
        ),
      );
      expect(painters(tester).map((p) => p.missing), [false, true, true]);
      expect(painters(tester).first.color, frequencyColors[0]);
      await tester.pumpWidget(
        frame(const TaxonAltitude(belts: {'Padanian area': 'common'})),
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
