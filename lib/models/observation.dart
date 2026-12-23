import 'dart:typed_data';
import 'identification_path.dart';
import 'map_position.dart';

enum IdentificationRank { undetermined, family, genus, species }

class ObservationPhotoData {
  const ObservationPhotoData(this.bytes, this.name);

  final Uint8List bytes;
  final String? name;

  Map<String, Object?> toMap() => {'bytes': bytes, 'name': name};

  factory ObservationPhotoData.fromMap(Map map) => ObservationPhotoData(
    _readPhotoBytes(map['bytes']),
    map['name'] as String?,
  );
}

Uint8List _readPhotoBytes(Object? value) => value is Uint8List
    ? value
    : Uint8List.fromList((value as List).cast<int>());

class Observation {
  Observation({
    required this.id,
    required this.createdAt,
    this.latitude,
    this.longitude,
    this.horizontalAccuracy,
    this.coordinateUncertaintyInMeters,
    this.gpsAltitude,
    this.altitudeAccuracy,
    this.seaLevelAltitude,
    this.seaLevelAccuracy,
    this.altitudeReference,
    this.positionMeasuredAt,
    this.positionProvider,
    this.satellitesUsed,
    this.positionMocked,
    this.substrate,
    this.notes = '',
    this.rank = IdentificationRank.undetermined,
    this.taxonName,
    this.photoBytes,
    this.photoName,
    this.additionalPhotos = const [],
    this.identificationPath,
    this.identificationMethod,
    this.plotId,
    this.plotPhotoKey,
    this.taxonItalicId,
    this.taxonGenusId,
    this.observedAt,
    this.sourcePlotId,
    this.sourcePlotName,
  });

  final String id;
  final DateTime createdAt;
  DateTime? observedAt;
  String? sourcePlotId, sourcePlotName;
  DateTime get eventDate => observedAt ?? createdAt;
  double? latitude;
  double? longitude;
  double? horizontalAccuracy;
  double? coordinateUncertaintyInMeters;
  double? gpsAltitude;
  double? altitudeAccuracy;
  double? seaLevelAltitude, seaLevelAccuracy;
  String? altitudeReference, positionProvider;
  DateTime? positionMeasuredAt;
  int? satellitesUsed;
  bool? positionMocked;
  String? substrate;
  String notes;
  IdentificationRank rank;
  String? taxonName;
  Uint8List? photoBytes;
  String? photoName;
  List<ObservationPhotoData> additionalPhotos;

  List<ObservationPhotoData> get photos => [
    if (photoBytes case final bytes? when bytes.isNotEmpty)
      ObservationPhotoData(bytes, photoName),
    ...additionalPhotos,
  ];
  IdentificationPath? identificationPath;
  String? identificationMethod;
  String? plotId, plotPhotoKey;
  int? taxonItalicId;
  String? taxonGenusId;
  String? get displayTaxonName => rank == IdentificationRank.genus &&
      taxonName != null && !RegExp(r'\bsp\.?$', caseSensitive: false).hasMatch(taxonName!.trim())
      ? '$taxonName sp.' : taxonName;
  String get identificationRankLabel => switch (rank) {
    IdentificationRank.genus => 'Genere',
    IdentificationRank.species => 'Specie',
    IdentificationRank.family => 'Famiglia',
    IdentificationRank.undetermined => 'Non determinato',
  };

  bool get hasPosition =>
      latitude != null &&
      longitude != null &&
      latitude!.isFinite &&
      longitude!.isFinite &&
      latitude!.abs() <= 90 &&
      longitude!.abs() <= 180;

  bool get isMapPosition => positionProvider == 'manual_map';

  double? get positionUncertaintyInMeters {
    final value =
        coordinateUncertaintyInMeters ??
        (isMapPosition ? null : horizontalAccuracy);
    return MapPosition.validUncertainty(value) ? value : null;
  }

  String get positionLabel => !hasPosition
      ? 'Posizione da aggiungere'
      : positionProvider == 'plot'
      ? 'Posizione del plot'
      : isMapPosition
      ? 'Punto scelto sulla mappa'
      : horizontalAccuracy != null && horizontalAccuracy! > 0
      ? '±${horizontalAccuracy!.toStringAsFixed(1)} m'
      : 'Accuratezza non disponibile';

  /// A manually selected point must not inherit a previous fix's GNSS metadata.
  Observation withMapPosition(
    double lat,
    double lon, {
    DateTime? selectedAt,
    double? uncertaintyInMeters,
    double? terrainAltitude,
    String? terrainSource,
  }) {
    if (!lat.isFinite ||
        !lon.isFinite ||
        lat.abs() > 85.05112878 ||
        lon.abs() > 180) {
      throw ArgumentError('Coordinate non valide per la mappa.');
    }
    if (!MapPosition.validUncertainty(uncertaintyInMeters)) {
      throw ArgumentError('Incertezza della posizione non valida.');
    }
    return copy({
      'latitude': lat,
      'longitude': lon,
      'horizontalAccuracy': null,
      'coordinateUncertaintyInMeters': uncertaintyInMeters,
      'gpsAltitude': null,
      'altitudeAccuracy': null,
      'seaLevelAltitude': terrainAltitude?.isFinite == true
          ? terrainAltitude
          : null,
      'seaLevelAccuracy': null,
      'altitudeReference': terrainAltitude?.isFinite == true
          ? terrainSource
          : null,
      'positionMeasuredAt': (selectedAt ?? DateTime.now()).toIso8601String(),
      'positionProvider': 'manual_map',
      'satellitesUsed': null,
      'positionMocked': null,
    });
  }

  /// Copy editable metadata without duplicating photo buffers.
  Observation copy([Map<String, Object?> changes = const {}]) =>
      Observation.fromMap({
          ...toMap(),
          ...changes,
          'photoBytes': null,
          'additionalPhotos': null,
        })
        ..photoBytes = photoBytes
        ..additionalPhotos = List.unmodifiable(additionalPhotos);

  Map<String, Object?> toMap() => {
    'id': id,
    'createdAt': createdAt.toIso8601String(),
    'latitude': latitude,
    'longitude': longitude,
    'horizontalAccuracy': horizontalAccuracy,
    if (coordinateUncertaintyInMeters != null)
      'coordinateUncertaintyInMeters': coordinateUncertaintyInMeters,
    'gpsAltitude': gpsAltitude,
    'altitudeAccuracy': altitudeAccuracy,
    'seaLevelAltitude': seaLevelAltitude,
    'seaLevelAccuracy': seaLevelAccuracy,
    'altitudeReference': altitudeReference,
    'positionMeasuredAt': positionMeasuredAt?.toIso8601String(),
    'positionProvider': positionProvider,
    'satellitesUsed': satellitesUsed,
    'positionMocked': positionMocked,
    'substrate': substrate,
    'notes': notes,
    'rank': rank.name,
    'taxonName': taxonName,
    'photoBytes': photoBytes,
    'photoName': photoName,
    if (additionalPhotos.isNotEmpty)
      'additionalPhotos': additionalPhotos.map((p) => p.toMap()).toList(),
    'identificationPath': identificationPath?.toMap(),
    if (identificationMethod != null)
      'identificationMethod': identificationMethod,
    if (observedAt != null) 'observedAt': observedAt!.toIso8601String(),
    if (sourcePlotId != null) 'sourcePlotId': sourcePlotId,
    if (sourcePlotName != null) 'sourcePlotName': sourcePlotName,
    if (plotId != null) 'plotId': plotId,
    if (plotPhotoKey != null) 'plotPhotoKey': plotPhotoKey,
    if (taxonItalicId != null) 'taxonItalicId': taxonItalicId,
    if (taxonGenusId != null) 'taxonGenusId': taxonGenusId,
  };

  factory Observation.fromMap(Map map) {
    final rankName = map['rank'] as String? ?? 'undetermined';
    return Observation(
      id: map['id'] as String,
      createdAt: DateTime.parse(map['createdAt'] as String),
      latitude: (map['latitude'] as num?)?.toDouble(),
      longitude: (map['longitude'] as num?)?.toDouble(),
      horizontalAccuracy: (map['horizontalAccuracy'] as num?)?.toDouble(),
      coordinateUncertaintyInMeters:
          (map['coordinateUncertaintyInMeters'] as num?)?.toDouble(),
      gpsAltitude: (map['gpsAltitude'] as num?)?.toDouble(),
      altitudeAccuracy: (map['altitudeAccuracy'] as num?)?.toDouble(),
      seaLevelAltitude: (map['seaLevelAltitude'] as num?)?.toDouble(),
      seaLevelAccuracy: (map['seaLevelAccuracy'] as num?)?.toDouble(),
      altitudeReference: map['altitudeReference'] as String?,
      positionMeasuredAt: DateTime.tryParse(
        map['positionMeasuredAt']?.toString() ?? '',
      ),
      positionProvider: map['positionProvider'] as String?,
      satellitesUsed: (map['satellitesUsed'] as num?)?.toInt(),
      positionMocked: map['positionMocked'] as bool?,
      substrate: map['substrate'] as String?,
      notes: map['notes'] as String? ?? '',
      rank: IdentificationRank.values.firstWhere(
        (e) => e.name == rankName,
        orElse: () => IdentificationRank.undetermined,
      ),
      taxonName: map['taxonName'] as String?,
      photoBytes: map['photoBytes'] == null
          ? null
          : _readPhotoBytes(map['photoBytes']),
      photoName: map['photoName'] as String?,
      additionalPhotos: List.unmodifiable(
        (map['additionalPhotos'] as List? ?? const []).cast<Map>().map(
          ObservationPhotoData.fromMap,
        ),
      ),
      identificationPath: IdentificationPath.fromMap(map['identificationPath']),
      identificationMethod: map['identificationMethod'] as String?,
      observedAt: DateTime.tryParse(map['observedAt']?.toString() ?? ''),
      sourcePlotId: map['sourcePlotId'] as String?,
      sourcePlotName: map['sourcePlotName'] as String?,
      plotId: map['plotId'] as String?,
      plotPhotoKey: map['plotPhotoKey'] as String?,
      taxonItalicId: (map['taxonItalicId'] as num?)?.toInt(),
      taxonGenusId: map['taxonGenusId'] as String?,
    );
  }
}
