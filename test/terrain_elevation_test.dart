import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:italicapp/models/observation.dart';
import 'package:italicapp/services/terrain_elevation.dart';

void main() {
  test(
    'Elevation lookup sends latitude and longitude in their named fields and accepts sea level',
    () async {
      final client = MockClient((request) async {
        expect(request.url.scheme, 'https');
        expect(request.url.queryParameters['latitude'], '46.478632');
        expect(request.url.queryParameters['longitude'], '10.680083');
        return http.Response(
          jsonEncode({
            'elevation': [0.0],
          }),
          200,
        );
      });
      expect(
        await TerrainElevation.lookup(46.478632, 10.680083, client: client),
        0,
      );
      client.close();
    },
  );
  test('Network and malformed results leave altitude unknown', () async {
    for (final body in [
      '{}',
      '{"elevation":[null]}',
      '{"elevation":[99999]}',
      'invalid',
    ]) {
      final client = MockClient((_) async => http.Response(body, 200));
      expect(await TerrainElevation.lookup(45, 11, client: client), isNull);
      client.close();
    }
    final client = MockClient(
      (_) async => throw http.ClientException('offline'),
    );
    expect(await TerrainElevation.lookup(45, 11, client: client), isNull);
    client.close();
    expect(() => TerrainElevation.lookup(91, 11), throwsArgumentError);
  });
  test(
    'A map elevation persists with its source and never inherits satellite accuracy',
    () {
      final old = Observation(
        id: 'test',
        createdAt: DateTime.now(),
        latitude: 45,
        longitude: 11,
        seaLevelAltitude: 100,
        gpsAltitude: 140,
        horizontalAccuracy: 3,
        seaLevelAccuracy: 5,
        satellitesUsed: 8,
      );
      final updated = old.withMapPosition(
        46,
        12,
        uncertaintyInMeters: 25,
        terrainAltitude: 1830,
        terrainSource: TerrainElevation.source,
      );
      final restored = Observation.fromMap(updated.toMap());
      expect(restored.seaLevelAltitude, 1830);
      expect(restored.altitudeReference, TerrainElevation.source);
      expect(restored.gpsAltitude, isNull);
      expect(restored.seaLevelAccuracy, isNull);
      expect(restored.horizontalAccuracy, isNull);
      expect(restored.satellitesUsed, isNull);
      expect(restored.coordinateUncertaintyInMeters, 25);
      expect(restored.withMapPosition(47, 13).seaLevelAltitude, isNull);
      expect(old.seaLevelAltitude, 100);
    },
  );
}
