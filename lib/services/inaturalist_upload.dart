import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import '../data/inaturalist_upload_repository.dart';
import '../models/observation.dart';
import 'field_dataset.dart';
import 'inaturalist_auth.dart';
import 'inaturalist_photo.dart';

enum INaturalistPrivacy { private, obscured, open }

/// Keep the direct-publishing rules separate from the bulk Darwin Core export.
/// A sourcePlotId may describe a detached record; retain its own metadata first.
Observation inaturalistEffective(Observation o, FieldDataset dataset) {
  final plot = dataset.plots
      .where((p) => p.id == (o.plotId ?? o.sourcePlotId))
      .firstOrNull;
  if (plot == null) return o;
  final inheritPosition = !o.hasPosition && plot.hasPosition;
  return o.copy({
    'observedAt': (o.observedAt ?? plot.sampledAt).toIso8601String(),
    'substrate': o.substrate ?? plot.substrate,
    if (inheritPosition) ...{
      'latitude': plot.latitude,
      'longitude': plot.longitude,
      'horizontalAccuracy': null,
      'coordinateUncertaintyInMeters': plot.positionUncertaintyInMeters,
      'positionProvider': 'plot',
      'positionMeasuredAt': plot.positionMeasuredAt?.toIso8601String(),
      'gpsAltitude': null,
      'altitudeAccuracy': null,
      'seaLevelAltitude': plot.seaLevelAltitude,
      'seaLevelAccuracy': plot.seaLevelAccuracy,
      'altitudeReference': plot.altitudeReference,
      'satellitesUsed': null,
      'positionMocked': null,
    },
    if (!inheritPosition &&
        o.seaLevelAltitude == null &&
        o.gpsAltitude == null &&
        plot.seaLevelAltitude != null) ...{
      'seaLevelAltitude': plot.seaLevelAltitude,
      'seaLevelAccuracy': plot.seaLevelAccuracy,
      'altitudeReference':
          'Plot: ${plot.altitudeReference ?? 'origine non specificata'}',
    },
  });
}

String _publicText(String value, Iterable<double?> coordinates) {
  var text = value;
  for (final coordinate in coordinates.whereType<double>()) {
    for (final candidate in {
      coordinate.toString(),
      for (var n = 3; n <= 8; n++) coordinate.toStringAsFixed(n),
    }) {
      if (candidate.contains('.') && candidate.split('.').last.length >= 3) {
        text = text.replaceAll(candidate, '[posizione omessa]');
      }
    }
  }
  // Also remove recognizable decimal-coordinate pairs and DMS notation.
  return text
      .replaceAll(
        RegExp(r'[-+]?\d{1,3}[.,]\d{3,}\s*[,;| /]\s*[-+]?\d{1,3}[.,]\d{3,}'),
        '[posizione omessa]',
      )
      .replaceAll(
        RegExp(r'\d{1,3}\s*°\s*\d{1,2}[^\n]*?[NSEW]', caseSensitive: false),
        '[posizione omessa]',
      );
}

Map<String, Object?> inaturalistObservationPayload(
  Observation observation,
  FieldDataset dataset, {
  required bool includeGps,
  INaturalistPrivacy privacy = INaturalistPrivacy.private,
  String recordedBy = '',
  String identifiedBy = '',
  bool includeFreeText = true,
  int? verifiedTaxonId,
}) {
  final o = inaturalistEffective(observation, dataset);
  final plot = dataset.plots
      .where((p) => p.id == (observation.plotId ?? observation.sourcePlotId))
      .firstOrNull;
  final coords = [o.latitude, o.longitude, plot?.latitude, plot?.longitude];
  final notes = <String>['Italic Go · dati DoLichens / Darwin Core'];
  void add(String key, Object? value) {
    if (value == null ||
        value.toString().trim().isEmpty ||
        (value is num && !value.isFinite))
      return;
    notes.add('$key: ${_publicText(value.toString(), coords)}');
  }

  add('scientificName', o.taxonName);
  add('taxonRank', o.rank.name);
  add('italicId', o.taxonItalicId);
  add('occurrenceID', 'urn:italicgo:occurrence:${o.id}');
  add('identificationMethod', o.identificationMethod);
  add('identificationPath', o.identificationPath?.toMap());
  add('recordedBy', recordedBy);
  add('identifiedBy', identifiedBy);
  if (includeFreeText) {
    add('substrato', o.substrate);
    add('note campione', o.notes);
  }
  if (includeGps) {
    add('origine posizione', o.positionProvider);
    add(
      'incertezza geografica (m)',
      o.hasPosition ? o.positionUncertaintyInMeters : null,
    );
    add('quota s.l.m. (m)', o.seaLevelAltitude);
    add('accuratezza quota s.l.m. (m)', o.seaLevelAccuracy);
    add('origine quota', o.altitudeReference);
    add('quota GPS (m, riferimento GNSS)', o.gpsAltitude);
    add('accuratezza quota GPS (m)', o.altitudeAccuracy);
  }
  add('plotID', plot?.id ?? o.plotId ?? o.sourcePlotId);
  if (includeFreeText) add('nome plot', plot?.name ?? o.sourcePlotName);
  if (plot != null) {
    add('data plot', plot.sampledAt.toIso8601String());
    add('superficie plot (m²)', plot.areaM2);
    if (includeFreeText) {
      add('substrato plot', plot.substrate);
      add('note plot', plot.notes);
    }
  }
  return {
    if (o.displayTaxonName?.trim().isNotEmpty == true)
      'species_guess': o.displayTaxonName!.trim(),
    if (verifiedTaxonId != null && verifiedTaxonId > 0)
      'taxon_id': verifiedTaxonId,
    'observed_on_string':
        o.eventDate.toIso8601String() +
        (o.eventDate.isUtc ? '' : _offset(o.eventDate.timeZoneOffset)),
    'description': notes.join('\n'),
    'geoprivacy': switch (privacy) {
      INaturalistPrivacy.private => 'private',
      INaturalistPrivacy.obscured => 'obscured',
      INaturalistPrivacy.open => null,
    },
    if (includeGps && o.hasPosition) ...{
      'latitude': o.latitude,
      'longitude': o.longitude,
      if (o.positionUncertaintyInMeters != null)
        'positional_accuracy': o.positionUncertaintyInMeters!.ceil(),
    },
  };
}

String _offset(Duration value) {
  final minutes = value.inMinutes.abs();
  return '${value.isNegative ? '-' : '+'}${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}';
}

class INaturalistUploadResult {
  const INaturalistUploadResult(
    this.id, {
    this.alreadySent = false,
    this.photoCount = 0,
  });
  final int id;
  final bool alreadySent;
  final int photoCount;
  Uri get url => Uri.parse('https://www.inaturalist.org/observations/$id');
}

class INaturalistUploader {
  INaturalistUploader({
    required this.auth,
    http.Client? client,
    INaturalistUploadRepository? repository,
    Future<Uint8List> Function(Uint8List)? preparePhoto,
  }) : client = client ?? http.Client(),
       repository = repository ?? INaturalistUploadRepository(),
       preparePhoto = preparePhoto ?? prepareINaturalistPhoto;
  final INaturalistAuth auth;
  final http.Client client;
  final INaturalistUploadRepository repository;
  final Future<Uint8List> Function(Uint8List) preparePhoto;
  static final _active = <String>{};
  static const _api = 'https://api.inaturalist.org/v1';

  Future<Map<String, Object?>?> status(Observation observation) async {
    await auth.load();
    final account = auth.session;
    return account == null
        ? null
        : repository.read('${account.userId}:${observation.id}');
  }

  Future<Map<String, Object?>?> exactTaxon(Observation observation) async {
    final name = observation.taxonName?.trim().replaceFirst(
      RegExp(r'\s+sp\.?$', caseSensitive: false),
      '',
    );
    if (name == null ||
        name.isEmpty ||
        observation.rank == IdentificationRank.undetermined)
      return null;
    final response = await client
        .get(
          Uri.parse('$_api/taxa').replace(
            queryParameters: {
              'q': name,
              'rank': observation.rank.name,
              'is_active': 'true',
              'per_page': '30',
            },
          ),
        )
        .timeout(const Duration(seconds: 25));
    _check(response);
    final entries = (jsonDecode(response.body)['results'] as List)
        .whereType<Map>()
        .where(
          (entry) =>
              entry['name']?.toString().toLowerCase() == name.toLowerCase() &&
              entry['rank'] == observation.rank.name &&
              entry['is_active'] == true &&
              entry['id'] is int,
        )
        .toList();
    return entries.length == 1
        ? Map<String, Object?>.from(entries.single)
        : null;
  }

  /// Only description is updated here; the current v1 PUT schema does not
  /// document location/date updates. Never send a taxon or replace photos.
  Future<INaturalistUploadResult> updateDescription(
    Observation observation,
    Map<String, Object?> payload,
  ) async {
    await auth.load();
    final account = auth.session;
    if (account == null)
      throw const INaturalistFailure('Collega prima iNaturalist.');
    final key = '${account.userId}:${observation.id}';
    if (!_active.add(key))
      throw const INaturalistFailure('Invio già in corso.');
    try {
      final state = await repository.read(key);
      if (state == null ||
          state['complete'] != true ||
          state['remoteDescriptionHash'] == null) {
        throw const INaturalistFailure(
          'Aggiornamento non verificabile: modifica la scheda direttamente su iNaturalist.',
        );
      }
      final headers = {
        'Authorization': 'Bearer ${await auth.bearer()}',
        'Accept': 'application/json',
      };
      if (auth.session?.userId != account.userId)
        throw const INaturalistFailure('Account cambiato.');
      final id = state['remoteId'] as int;
      final remote = await _find(id, headers, account.userId, state['uuid']);
      final current = remote?['description'];
      if (current is! String)
        throw const INaturalistFailure('Descrizione remota non verificabile.');
      if (state['nativeFingerprint'] != _nativeFingerprint(payload))
        throw const INaturalistFailure(
          'Sono cambiati dati nativi (data, posizione, privacy o taxon). Modificali direttamente su iNaturalist.',
        );
      final proposed = payload['description'] as String;
      final oldHash = _textHash(current), newHash = _textHash(proposed);
      if (oldHash != state['remoteDescriptionHash'] &&
          oldHash != state['pendingDescriptionHash']) {
        throw const INaturalistFailure(
          'La descrizione è stata modificata su iNaturalist. Apri la scheda per risolvere il conflitto.',
        );
      }
      if (oldHash != newHash) {
        state['pendingDescriptionHash'] = newHash;
        await repository.write(state);
        if (auth.session?.userId != account.userId)
          throw const INaturalistFailure('Account cambiato.');
        final response = await client
            .put(
              Uri.parse('$_api/observations/$id'),
              headers: {...headers, 'Content-Type': 'application/json'},
              body: jsonEncode({
                'ignore_photos': true,
                'observation': {'description': proposed},
              }),
            )
            .timeout(const Duration(seconds: 45));
        _check(response);
      }
      final verified = await _find(id, headers, account.userId, state['uuid']);
      if (verified?['description'] != proposed)
        throw const INaturalistFailure(
          'Aggiornamento non ancora verificato. Riprova.',
        );
      final before = (remote?['observation_photos'] as List? ?? [])
          .whereType<Map>()
          .map((p) => p['id'])
          .toSet();
      final after = (verified?['observation_photos'] as List? ?? [])
          .whereType<Map>()
          .map((p) => p['id'])
          .toSet();
      if (!after.containsAll(before))
        throw const INaturalistFailure(
          'Le foto remote sono cambiate: verifica la scheda su iNaturalist.',
        );
      state['remoteDescriptionHash'] = newHash;
      state.remove('pendingDescriptionHash');
      state['descriptionUpdatedAt'] = DateTime.now().toUtc().toIso8601String();
      state['fingerprint'] = _textHash(jsonEncode(payload));
      await repository.write(state);
      return INaturalistUploadResult(id, photoCount: after.length);
    } finally {
      _active.remove(key);
    }
  }

  static String _nativeFingerprint(Map<String, Object?> payload) =>
      _textHash(jsonEncode(Map.of(payload)..remove('description')));

  static String _textHash(String value) =>
      sha256.convert(utf8.encode(value)).toString();

  Future<INaturalistUploadResult> send(
    Observation observation,
    Map<String, Object?> payload,
  ) async {
    await auth.load();
    final account = auth.session;
    if (account == null) {
      throw const INaturalistFailure('Collega prima iNaturalist.');
    }
    final key = '${account.userId}:${observation.id}';
    if (!_active.add(key)) {
      throw const INaturalistFailure('Invio già in corso.');
    }
    try {
      return await _send(observation, payload, key, account.userId);
    } finally {
      _active.remove(key);
    }
  }

  Future<INaturalistUploadResult> _send(
    Observation observation,
    Map<String, Object?> payload,
    String key,
    int userId,
  ) async {
    final bearer = await auth.bearer();
    final headers = {
      'Authorization': 'Bearer $bearer',
      'Accept': 'application/json',
    };
    final selected = observation.photos
        .where((p) => p.bytes.isNotEmpty)
        .toList();
    final hashes = selected
        .map((p) => sha256.convert(p.bytes).toString())
        .toList();
    final fingerprint = sha256
        .convert(utf8.encode(jsonEncode(payload)))
        .toString();
    var state = await repository.read(key);
    if (state?['complete'] == true) {
      final existing = await _find(
        state!['remoteId'],
        headers,
        userId,
        state['uuid'],
      );
      if (existing == null)
        throw const INaturalistFailure(
          'Osservazione collegata non trovata. Nessun duplicato creato.',
        );
      if (state['fingerprint'] != fingerprint ||
          (state['photoHashes'] != null &&
              jsonEncode(state['photoHashes']) != jsonEncode(hashes))) {
        throw const INaturalistFailure(
          'Il campione o le opzioni sono cambiati. Apri l’osservazione collegata per aggiornarla senza duplicarla.',
        );
      }
      return INaturalistUploadResult(
        state['remoteId'] as int,
        alreadySent: true,
        photoCount: (state['photos'] as List?)?.length ?? 0,
      );
    }
    if (state != null &&
        (state['fingerprint'] != fingerprint ||
            (state['photoHashes'] != null &&
                jsonEncode(state['photoHashes']) != jsonEncode(hashes)))) {
      throw const INaturalistFailure(
        'È presente un invio incompleto con dati diversi. Riprendi con le opzioni originali.',
      );
    }
    // Prepare before creating a remote observation: an unreadable photo must
    // not leave an empty remote record. This copy has no old EXIF coordinates.
    final prepared = <Uint8List>[];
    for (final photo in selected) {
      prepared.add(await preparePhoto(photo.bytes));
    }
    if (auth.session?.userId != userId) {
      throw const INaturalistFailure('Account cambiato. Riprova.');
    }
    state ??= {
      'id': key,
      'uuid': _uuid(),
      'photoUuid': _uuid(),
      'fingerprint': fingerprint,
      'createAttempted': false,
      'photoAttempted': false,
    };
    final checkpoints =
        (state['photos'] as List?)
            ?.map((e) => Map<String, Object?>.from(e as Map))
            .toList() ??
        [
          for (var i = 0; i < prepared.length; i++)
            {
              'uuid': i == 0 ? state['photoUuid'] : _uuid(),
              'attempted': i == 0 && state['photoAttempted'] == true,
              'complete': false,
            },
        ];
    state['photos'] = checkpoints;
    state['photoHashes'] = hashes;
    state['nativeFingerprint'] = _nativeFingerprint(payload);
    state['privacy'] = payload['geoprivacy'];
    state['includesGps'] =
        payload.containsKey('latitude') ||
        (payload['description'] as String? ?? '').contains('quota s.l.m. (m)');
    state['includesFreeText'] = RegExp(
      r'^(substrato|note campione|nome plot|note plot):',
      multiLine: true,
    ).hasMatch(payload['description'] as String? ?? '');
    state['taxonId'] = payload['taxon_id'];
    await repository.write(state);
    Map? remote;
    if (state['createAttempted'] == true) {
      remote = await _find(
        state['remoteId'] ?? state['uuid'],
        headers,
        userId,
        state['uuid'],
      );
      if (remote == null) {
        // A lost POST response is ambiguous; never blindly repeat a write.
        throw const INaturalistFailure(
          'Invio non ancora confermato da iNaturalist. Riprova più tardi per evitare duplicati.',
        );
      }
    } else {
      state['createAttempted'] = true;
      await repository.write(state);
      final response = await client
          .post(
            Uri.parse('$_api/observations'),
            headers: {...headers, 'Content-Type': 'application/json'},
            body: jsonEncode({
              'observation': {...payload, 'uuid': state['uuid']},
            }),
          )
          .timeout(const Duration(seconds: 45));
      if (response.statusCode >= 400 &&
          response.statusCode < 500 &&
          response.statusCode != 408 &&
          response.statusCode != 409) {
        state['createAttempted'] = false;
        await repository.write(state);
      }
      _check(response);
      remote = _result(response);
      _owner(remote, userId, state['uuid']);
    }
    final id = remote['id'] as int;
    state['remoteId'] = id;
    await repository.write(state);
    for (var i = 0; i < prepared.length; i++) {
      if (auth.session?.userId != userId)
        throw const INaturalistFailure('Account cambiato. Invio sospeso.');
      final checkpoint = checkpoints[i];
      if (checkpoint['complete'] == true) continue;
      final attached = (remote['observation_photos'] as List? ?? []).any(
        (p) => p is Map && p['uuid'] == checkpoint['uuid'],
      );
      if (!attached) {
        if (checkpoint['attempted'] == true) {
          throw INaturalistFailure(
            'Foto ${i + 1} non ancora confermata. Riprova più tardi. Osservazione: $id.',
          );
        }
        checkpoint['attempted'] = true;
        // Maintain compatibility with the first-photo journal from older versions.
        if (i == 0) state['photoAttempted'] = true;
        await repository.write(state);
        final request =
            http.MultipartRequest('POST', Uri.parse('$_api/observation_photos'))
              ..headers.addAll(headers)
              ..fields['observation_photo[observation_id]'] = '$id'
              ..fields['observation_photo[uuid]'] = checkpoint['uuid'] as String
              ..files.add(
                http.MultipartFile.fromBytes(
                  'file',
                  prepared[i],
                  filename: 'Italic-Go-${i + 1}.png',
                  contentType: MediaType('image', 'png'),
                ),
              );
        final response = await http.Response.fromStream(
          await client.send(request).timeout(const Duration(seconds: 90)),
        ).timeout(const Duration(seconds: 90));
        if (response.statusCode >= 400 &&
            response.statusCode < 500 &&
            response.statusCode != 408 &&
            response.statusCode != 409) {
          checkpoint['attempted'] = false;
          if (i == 0) state['photoAttempted'] = false;
          await repository.write(state);
        }
        _check(response);
        final result = _result(response);
        if (result['id'] is! int ||
            (result['uuid'] != null && result['uuid'] != checkpoint['uuid'])) {
          throw const INaturalistFailure(
            'Foto non confermata. Riprova più tardi.',
          );
        }
        checkpoint['remoteId'] = result['id'];
      }
      checkpoint['complete'] = true;
      await repository.write(state);
    }
    final verified = await _find(id, headers, userId, state['uuid']);
    final attachments = (verified?['observation_photos'] as List? ?? [])
        .whereType<Map>();
    if (verified == null ||
        checkpoints.any(
          (p) => !attachments.any(
            (a) =>
                a['uuid'] == p['uuid'] ||
                (p['remoteId'] != null && a['id'] == p['remoteId']),
          ),
        )) {
      throw const INaturalistFailure(
        'Osservazione o foto non ancora visibili sul server. Riprova la verifica senza duplicare.',
      );
    }
    _verifyPayload(verified, payload);
    state['complete'] = true;
    state['completedAt'] = DateTime.now().toUtc().toIso8601String();
    if (verified['description'] is String &&
        verified['description'] == payload['description'])
      state['remoteDescriptionHash'] = _textHash(
        verified['description'] as String,
      );
    await repository.write(state);
    return INaturalistUploadResult(id, photoCount: prepared.length);
  }

  // The remote read (not just a successful POST) must show the expected data.
  // Private coordinates can only be checked through the owner's authenticated read.
  void _verifyPayload(Map remote, Map<String, Object?> expected) {
    final mismatches = <String>[];
    if (remote['description'] != expected['description'])
      mismatches.add('descrizione');
    final expectedDate = DateTime.tryParse(
      expected['observed_on_string'] as String? ?? '',
    );
    final observed = DateTime.tryParse(
      remote['time_observed_at']?.toString() ?? '',
    );
    if (expectedDate != null) {
      if (observed != null) {
        if (observed.difference(expectedDate).abs() >
            const Duration(seconds: 1))
          mismatches.add('data/ora');
      } else if (remote['observed_on']?.toString().split('T').first !=
          (expected['observed_on_string'] as String).split('T').first) {
        mismatches.add('data');
      } else {
        mismatches.add('ora non verificabile');
      }
    }
    final location = remote['private_location'] ?? remote['location'];
    final parts = location?.toString().split(',') ?? <String>[];
    if (expected.containsKey('latitude')) {
      final lat = parts.length == 2 ? double.tryParse(parts[0]) : null;
      final lon = parts.length == 2 ? double.tryParse(parts[1]) : null;
      if (lat == null ||
          lon == null ||
          (lat - (expected['latitude'] as num)).abs() > 0.000001 ||
          (lon - (expected['longitude'] as num)).abs() > 0.000001)
        mismatches.add('coordinate');
    } else if (location != null && location.toString().isNotEmpty) {
      mismatches.add('posizione inattesa');
    }
    if (expected.containsKey('positional_accuracy') &&
        remote['positional_accuracy'] != expected['positional_accuracy'])
      mismatches.add('incertezza');
    if (expected['geoprivacy'] != null &&
        remote['geoprivacy'] != expected['geoprivacy'])
      mismatches.add('privacy');
    if (expected['taxon_id'] != null) {
      if ((remote['taxon'] as Map?)?['id'] != expected['taxon_id'])
        mismatches.add('taxon');
    } else if (expected['species_guess'] != null &&
        remote['species_guess'] != expected['species_guess'])
      mismatches.add('nome');
    if (mismatches.isNotEmpty)
      throw INaturalistFailure(
        'Dati remoti non corrispondenti: ${mismatches.join(', ')}. Apri la scheda collegata; nessun duplicato creato.',
      );
  }

  Future<Map?> _find(
    Object? id,
    Map<String, String> headers,
    int userId,
    Object? uuid,
  ) async {
    final uri = id is int
        ? Uri.parse('$_api/observations/$id')
        : Uri.parse('$_api/observations').replace(
            queryParameters: {
              'uuid': '$uuid',
              'user_id': '$userId',
              'per_page': '1',
            },
          );
    final response = await client
        .get(uri, headers: headers)
        .timeout(const Duration(seconds: 25));
    if (response.statusCode == 404) return null;
    _check(response);
    final values = jsonDecode(response.body)['results'] as List;
    if (values.isEmpty) return null;
    final remote = values.single as Map;
    _owner(remote, userId, uuid);
    return remote;
  }

  void _owner(Map remote, int userId, Object? uuid) {
    if ((remote['user'] as Map?)?['id'] != userId ||
        remote['uuid'] != uuid ||
        remote['id'] is! int) {
      throw const INaturalistFailure(
        'Risposta iNaturalist non verificata. Nessun altro invio automatico.',
      );
    }
  }

  Map _result(http.Response response) {
    final decoded = jsonDecode(response.body);
    if (decoded is Map && decoded['results'] is List) {
      return (decoded['results'] as List).single as Map;
    }
    return decoded as Map;
  }

  void _check(http.Response response) {
    if (response.statusCode < 200 || response.statusCode >= 300) {
      if (response.statusCode == 401 || response.statusCode == 403) {
        throw const INaturalistFailure(
          'Accesso non autorizzato. Ricollega iNaturalist.',
        );
      }
      if (response.statusCode == 429) {
        throw const INaturalistFailure(
          'iNaturalist è occupato. Riprova più tardi.',
        );
      }
      throw const INaturalistFailure(
        'iNaturalist non ha confermato l’invio. Riprova più tardi.',
      );
    }
  }
}

String _uuid() {
  final random = Random.secure();
  final bytes = List.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}
