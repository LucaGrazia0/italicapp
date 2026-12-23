import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:italicapp/data/italic_reference_repository.dart';
import 'package:italicapp/theme/app_theme.dart';
import 'package:italicapp/widgets/taxon_altitude.dart';
import 'package:italicapp/widgets/taxon_summary.dart';

/// Optional screenshot generation in CI: actual widgets and catalogue values,
/// not illustrative placeholder data. This does not change scientific assets.
void main() {
  const enabled = bool.fromEnvironment('ITALIC_PREVIEW');
  testWidgets('Export actual ecology component previews', (tester) async {
    final list =
        jsonDecode(
              File('assets/italic/italic_checklist.json').readAsStringSync(),
            )['taxa']
            as List;
    await tester.runAsync(() async {
      final font = FontLoader('Roboto')
        ..addFont(rootBundle.load('assets/fonts/Roboto-Regular.ttf'))
        ..addFont(rootBundle.load('assets/fonts/Roboto-Bold.ttf'));
      await font.load();
    });
    tester.view.physicalSize = const Size(390, 1250);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final (prefix, filename) in [
      ('Cetraria islandica ', 'cetraria'),
      ('Physcia adscendens ', 'physcia'),
    ]) {
      final row = list.firstWhere(
        (r) => (r['scientificName'] as String).startsWith(prefix),
      );
      final taxon = ItalicTaxon.fromMap(Map<String, dynamic>.from(row as Map));
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            appBar: AppBar(title: const Text('Scheda ITALIC')),
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    taxon.scientificName,
                    style: const TextStyle(
                      fontSize: 22,
                      fontStyle: FontStyle.italic,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  TaxonTraitSummary(taxon: taxon),
                  const Text(
                    'Distribuzione per fasce ed ecoregioni',
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
                  ),
                  TaxonAltitude(
                    key: ValueKey(taxon.scientificName),
                    belts: taxon.belts,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile('previews/$filename.png'),
      );
    }
  }, skip: !enabled);
}
