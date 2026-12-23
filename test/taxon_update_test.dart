import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:idb_shim/idb_client_memory.dart';
import 'package:italicapp/app_store.dart';
import 'package:italicapp/data/italic_reference_repository.dart';
import 'package:italicapp/data/observation_repository.dart';
import 'package:italicapp/models/observation.dart';
import 'package:italicapp/pages/species_name_page.dart';
import 'package:italicapp/pages/species_picker_page.dart';
import 'package:italicapp/services/manual_species.dart';
import 'package:italicapp/services/taxon_presentation.dart';
import 'package:italicapp/widgets/taxon_summary.dart';
import 'observation_export_test.dart' show exampleObservation;

const species = ItalicTaxon(
  scientificName: 'Cladonia rangiferina (L.) F.H. Wigg.',
  italicId: 123,
  synonyms: ['Lichen rangiferinus'],
);
const genus = ItalicGenus(name: 'Cladonia', catalogId: 81);

class MemoryStore extends AppStore {
  MemoryStore() : super(ObservationRepository(factory: newIdbFactoryMemory()));
  @override
  Future<void> save(Observation observation) async {
    observations = [observation];
    notifyListeners();
  }
}

void main() {
  test('Genus and species IDs remain distinct; refinement preserves metadata', () async {
    final original = exampleObservation()
      ..additionalPhotos = [ObservationPhotoData(Uint8List.fromList([4, 5]), 'extra.png')]
      ..plotId = 'plot-a';
    final initial = original.toMap();
    final repository = ObservationRepository(factory: newIdbFactoryMemory());
    addTearDown(repository.close);
    final assigned = assignSpecies(original, genus);
    expect(assigned.rank, IdentificationRank.genus);
    expect(assigned.displayTaxonName, 'Cladonia sp.');
    expect(assigned.taxonItalicId, isNull);
    expect(assigned.taxonGenusId, 'italic-genus:81');
    await repository.save(assigned);
    final saved = (await repository.all()).single;
    expect(saved.toMap(), assigned.toMap());
    final restored = assignSpecies(saved, species);
    await repository.save(restored);
    final refined = (await repository.all()).single;
    expect(refined.taxonGenusId, isNull);
    final expected = Map<String, Object?>.of(initial)..addAll({
      'taxonName': species.scientificName,
      'taxonItalicId': 123,
      'rank': 'species',
      'identificationMethod': 'manual',
    });
    expect(refined.toMap(), expected);
    expect(original.toMap(), initial);
    expect(Observation.fromMap(initial).taxonGenusId, isNull);
  });

  testWidgets('Picker supports genus and synonym selection', (tester) async {
    final store = MemoryStore();
    var record = Observation(id: 'sample', createdAt: DateTime(2026), notes: 'keep');
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) =>
      Scaffold(body: TextButton(
        onPressed: () async {
          final result = await chooseObservationSpecies(context, store: store,
            observation: record, loadTaxa: () async => [species]);
          if (result != null) record = result;
        },
        child: const Text('Apri selettore'),
      )),
    )));
    await tester.tap(find.text('Apri selettore'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Genere'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('species-picker-search')), 'Cladonia sp.');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('pick-genus-Cladonia')));
    await tester.pumpAndSettle();
    expect(record.rank, IdentificationRank.genus);
    expect(record.taxonGenusId, 'italic-checklist-genus:Cladonia');
    await tester.tap(find.text('Apri selettore'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('species-picker-search')), 'Lichen rangiferinus');
    await tester.pumpAndSettle();
    expect(find.text('Trovato tramite il sinonimo: Lichen rangiferinus'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('pick-species-123')));
    await tester.pumpAndSettle();
    expect(record.taxonItalicId, 123);
    expect(record.taxonGenusId, isNull);
    expect(record.notes, 'keep');
  });

  for (final (input, rank, id) in [
    ('Cladonia sp.', IdentificationRank.genus, null),
    ('Lichen rangiferinus', IdentificationRank.species, 123),
    ('Cladonia rangiferina', IdentificationRank.species, 123),
  ]) {
    testWidgets('Manual identification of $input preserves ID', (tester) async {
      final store = MemoryStore();
      final observation = Observation(id: 'manual', createdAt: DateTime(2026), notes: 'keep');
      await tester.pumpWidget(MaterialApp(home: SpeciesNamePage(
        store: store, observation: observation, loadTaxa: () async => [species],
      )));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('manual-species-name')), input);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('save-manual-species')));
      await tester.pumpAndSettle();
      final saved = store.observations.single;
      expect(saved.rank, rank);
      expect(saved.taxonItalicId, id);
      expect(saved.taxonGenusId, rank == IdentificationRank.genus ? 'italic-checklist-genus:Cladonia' : null);
      expect(saved.notes, 'keep');
      expect(saved.taxonName, rank == IdentificationRank.genus ? 'Cladonia' : species.scientificName);
    });
  }

  test('Description preserves original scientific text', () {
    const source = 'Thallus foliose. Spot tests: K+ yellow. Chemistry: atranorin.';
    final sections = descriptionSections(source);
    expect(sections.map((s) => s.title), ['Morfologia', 'Spot test', 'Chimica']);
    expect(sections.map((s) => s.text).join(' '), source);
    expect(descriptionSections('Unclassified text.').single.title, 'Descrizione originale');
    expect(descriptionSections(null), isEmpty);
  });

  test('Region citations remain associated, including nested parentheses', () {
    const raw = 'N - Frl (A 2001), Lig (Author Frl 2004, B (ed.) 2010), Lomb. C - Sar (C 2020).';
    final details = regionalReferences(raw);
    expect(details.keys, ['Friuli-Venezia Giulia', 'Liguria', 'Lombardia', 'Sardegna']);
    expect(details['Liguria']!.single, 'Lig (Author Frl 2004, B (ed.) 2010)');
    expect(details['Friuli-Venezia Giulia']!.single, 'Frl (A 2001)');
    expect(regionalReferences('N - Lig (missing closing bracket'), isEmpty);
  });

  testWidgets('Regional accordion opens only the cited region', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body:
      RegionalDistribution(source: 'N - Lig (A 2001), Lomb (B 2020).'),
    )));
    expect(find.text('Lig (A 2001)'), findsNothing);
    await tester.tap(find.text('Liguria'));
    await tester.pumpAndSettle();
    expect(find.text('Lig (A 2001)'), findsOneWidget);
    expect(find.text('Lomb (B 2020).'), findsNothing);
  });

  testWidgets('Multiple verified trait indicators are visible on narrow phones', (tester) async {
    tester.view.physicalSize = const Size(320, 650);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body:
      TaxonTraitSummary(taxon: ItalicTaxon(scientificName: 'Example',
        ecologyCodes: {'growthForm': 'Fol.n', 'photobiont': 'Ch-Cy.h', 'substrata': 'Terr-Epiph'},
      )),
    )));
    for (final label in ['Foglioso a lobi stretti', 'Alghe verdi', 'Cianobatteri',
      'Suolo, muschi e detriti', 'Corteccia']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('Matrix distinguishes absent and unknown', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SingleChildScrollView(child:
      BeltFrequencyMatrix(belts: {'Alpine belt': 'absent', 'Montane belt': 'rare', 'Padanian area': 'unclassified'}),
    ))));
    final table = tester.widget<DataTable>(find.byType(DataTable));
    expect(table.columns.length, 11);
    expect(table.rows.length, 9);
    expect((table.rows.first.cells.last.child as Text).data, 'absent');
    expect((table.rows[1].cells.last.child as Text).data, '—');
    expect(find.byIcon(Icons.check), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });
}
