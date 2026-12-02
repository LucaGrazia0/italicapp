import 'dart:convert';
import 'package:http/http.dart' as http;

/// A DEM estimate is not a GPS height or a measured vertical accuracy.
class TerrainElevation {
  static const source =
      'Copernicus DEM GLO-90 · Open-Meteo · quota stimata del terreno';
  static Future<double?> lookup(
    double latitude,
    double longitude, {
    http.Client? client,
  }) async {
    if (!latitude.isFinite ||
        !longitude.isFinite ||
        latitude.abs() > 90 ||
        longitude.abs() > 180) {
      throw ArgumentError('Coordinate non valide.');
    }
    final connection = client ?? http.Client();
    try {
      final response = await connection
          .get(
            Uri.https('api.open-meteo.com', '/v1/elevation', {
              'latitude': latitude.toString(),
              'longitude': longitude.toString(),
            }),
          )
          .timeout(const Duration(seconds: 6));
      if (response.statusCode != 200) return null;
      final data = jsonDecode(response.body);
      if (data is! Map ||
          data['elevation'] is! List ||
          (data['elevation'] as List).length != 1) {
        return null;
      }
      final value = data['elevation'][0];
      return value is num && value.isFinite && value >= -500 && value <= 9000
          ? value.toDouble()
          : null;
    } catch (_) {
      return null;
    } finally {
      if (client == null) connection.close();
    }
  }
}
