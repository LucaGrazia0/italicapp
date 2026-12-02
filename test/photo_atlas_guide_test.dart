import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:idb_shim/idb_client_memory.dart';
import 'package:italicapp/pages/welcome_guide_page.dart';
import 'package:italicapp/services/photo_atlas.dart';

void main() {
  test(
    'Verified photo parts are resumable, available without network and removable',
    () async {
      final factory = newIdbFactoryMemory();
      final names = ['${'a' * 24}.webp', '${'b' * 24}.webp'];
      final parts = [
        Uint8List.fromList([0, 1, 2]),
        Uint8List.fromList([3, 4, 5]),
      ];
      Future<PhotoAtlasManifest> fixture() async => PhotoAtlasManifest.fromMap({
        'schemaVersion': 1,
        'releaseTag': 'atlante-foto-v1',
        'version': '0123456789abcdef',
        'bytes': 6,
        'parts': [
          for (final (i, bytes) in parts.indexed)
            {
              'file': 'italic-atlas-0${i + 1}.bin',
              'bytes': bytes.length,
              'sha256': sha256.convert(bytes).toString(),
            },
        ],
        'photos': {
          names[0]: [0, 1, 2],
          names[1]: [1, 0, 3],
        },
      });
      final requests = <int>[];
      bool corrupt = true;
      final atlas = PhotoAtlas(
        factory: factory,
        loadManifest: fixture,
        clientFactory: () => MockClient((request) async {
          final index = request.url.path.endsWith('01.bin') ? 0 : 1;
          requests.add(index);
          return http.Response.bytes(
            index == 1 && corrupt ? [9, 9, 9] : parts[index],
            200,
          );
        }),
      );
      await atlas.download();
      expect(atlas.ready, isFalse);
      expect(atlas.storedBytes, 3);
      expect(atlas.error, isNotNull);
      expect(await atlas.image(names[0]), [1, 2]);
      expect(await atlas.image(names[1]), isNull);
      corrupt = false;
      await atlas.download();
      expect(requests, [0, 1, 1]);
      expect(atlas.ready, isTrue);
      final reopened = PhotoAtlas(
        factory: factory,
        loadManifest: fixture,
        clientFactory: () => throw StateError('Offline'),
      );
      await reopened.initialize();
      expect(reopened.ready, isTrue);
      expect(await reopened.image(names[1]), [3, 4, 5]);
      expect(await reopened.guideSeen(), isFalse);
      await reopened.markGuideSeen();
      await reopened.remove();
      expect(reopened.storedBytes, 0);
      expect(await reopened.image(names[1]), isNull);
      expect(await reopened.guideSeen(), isTrue);
    },
  );

  testWidgets(
    'The first run guide has five steps and is remembered when dismissed',
    (tester) async {
      final atlas = PhotoAtlas(factory: newIdbFactoryMemory());
      const diary = Scaffold(body: Text('Diario di prova'));
      await tester.pumpWidget(
        MaterialApp(
          home: FirstRunGuide(atlas: atlas, child: diary),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Porta le foto sul campo'), findsOneWidget);
      for (final title in [
        'Identifica con le chiavi',
        'Dal diario al plot',
        'Ritrova i campioni sulla mappa',
        'Condividi con iNaturalist',
      ]) {
        await tester.tap(find.text('Continua'));
        await tester.pumpAndSettle();
        expect(find.text(title), findsOneWidget);
      }
      await tester.tap(find.text('Apri il diario'));
      await tester.pumpAndSettle();
      expect(find.text('Diario di prova'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        MaterialApp(
          home: FirstRunGuide(atlas: atlas, child: diary),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Guida rapida'), findsNothing);
      expect(find.text('Diario di prova'), findsOneWidget);
    },
  );
}
