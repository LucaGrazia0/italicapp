import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:idb_shim/idb.dart';

import '../data/observation_database.dart';
import 'photo_atlas_files.dart';

class PhotoAtlasPart {
  const PhotoAtlasPart(this.file, this.bytes, this.digest);
  final String file, digest;
  final int bytes;
}

class PhotoAtlasManifest {
  PhotoAtlasManifest.fromMap(Map data)
    : version = data['version'] as String,
      bytes = data['bytes'] as int {
    if (data['schemaVersion'] != 1 ||
        data['releaseTag'] != 'atlante-foto-v1' ||
        !RegExp(r'^[a-f0-9]{16}$').hasMatch(version)) {
      throw const FormatException('Atlante non riconosciuto');
    }
    parts = [
      for (final (index, item) in (data['parts'] as List).indexed)
        _part(index, item as Map),
    ];
    if (parts.isEmpty ||
        parts.length > 99 ||
        parts.fold(0, (sum, p) => sum + p.bytes) != bytes) {
      throw const FormatException('Dimensione dell’atlante non valida');
    }
    locations = {
      for (final entry in (data['photos'] as Map).entries)
        entry.key as String: _location(
          entry.key as String,
          entry.value as List,
        ),
    };
    if (locations.isEmpty) throw const FormatException('Atlante vuoto');
  }

  static const asset = 'assets/italic/photo_atlas_v1.json';
  static const downloadBase =
      'https://github.com/LucaGrazia0/italicapp/releases/download/atlante-foto-v1/';
  final String version;
  final int bytes;
  late final List<PhotoAtlasPart> parts;
  late final Map<String, (int, int, int)> locations;

  PhotoAtlasPart _part(int index, Map item) {
    final expected =
        'italic-atlas-${(index + 1).toString().padLeft(2, '0')}.bin';
    final size = item['bytes'] as int;
    final hash = item['sha256'] as String;
    if (item['file'] != expected ||
        size <= 0 ||
        size > 6 * 1024 * 1024 ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(hash)) {
      throw const FormatException('Parte dell’atlante non valida');
    }
    return PhotoAtlasPart(expected, size, hash);
  }

  (int, int, int) _location(String name, List values) {
    if (values case [int part, int offset, int length]) {
      if (RegExp(r'^[a-f0-9]{24}\.webp$').hasMatch(name) &&
          part >= 0 &&
          part < parts.length &&
          offset >= 0 &&
          length > 0 &&
          offset + length <= parts[part].bytes) {
        return (part, offset, length);
      }
    }
    throw const FormatException('Posizione fotografica non valida');
  }

  static Future<PhotoAtlasManifest> load() async => PhotoAtlasManifest.fromMap(
    jsonDecode(await rootBundle.loadString(asset)) as Map,
  );
}

class PhotoAtlas extends ChangeNotifier {
  PhotoAtlas({
    this.factory,
    this.clientFactory = http.Client.new,
    this.loadManifest = PhotoAtlasManifest.load,
    this.baseUri,
  });

  static final shared = PhotoAtlas();
  final IdbFactory? factory;
  final http.Client Function() clientFactory;
  final Future<PhotoAtlasManifest> Function() loadManifest;
  final Uri? baseUri;
  Future<Database>? _opening;
  Future<void>? _loading;
  PhotoAtlasManifest? manifest;
  final _installed = <int>{};
  (int, Future<Uint8List?>)? _cached;
  bool downloading = false;
  bool removing = false;
  bool _pauseRequested = false;
  int transferred = 0;
  int revision = 0;
  String? error;

  int get storedBytes {
    final data = manifest;
    return data == null
        ? 0
        : _installed.fold(0, (sum, p) => sum + data.parts[p].bytes);
  }

  bool get ready =>
      manifest != null && _installed.length == manifest!.parts.length;
  bool get working => downloading || removing;
  bool get _useFiles => atlasFilesSupported && factory == null;

  Future<Database> _database() => _opening ??= _open();

  Future<Database> _open() async {
    try {
      final provider = factory ?? await observationDatabaseFactory();
      if (provider == null) throw StateError('Archivio locale non disponibile');
      return await provider.open(
        'italicapp_photo_atlas',
        version: 1,
        onUpgradeNeeded: (event) {
          event.database.createObjectStore('parts');
          event.database.createObjectStore('preferences');
        },
      );
    } catch (_) {
      _opening = null;
      rethrow;
    }
  }

  Future<void> initialize() => _loading ??= _readIndex();

  Future<void> _readIndex() async {
    try {
      final data = await loadManifest();
      final keys = _useFiles ? await atlasFileKeys() : await _partKeys();
      manifest = data;
      _installed.addAll(
        data.parts.indexed
            .where((e) => keys.contains('${data.version}/${e.$2.file}'))
            .map((e) => e.$1),
      );
      notifyListeners();
    } catch (_) {
      _loading = null;
      rethrow;
    }
  }

  Future<Set<Object>> _partKeys() async {
    final tx = (await _database()).transaction('parts', idbModeReadOnly);
    final keys = (await tx.objectStore('parts').getAllKeys()).toSet();
    await tx.completed;
    return keys;
  }

  Future<void> _writePart(int index, Uint8List bytes) async {
    if (_useFiles) return writeAtlasFile(_key(index), bytes);
    final tx = (await _database()).transaction('parts', idbModeReadWrite);
    await tx.objectStore('parts').put(bytes, _key(index));
    await tx.completed;
  }

  Future<bool> guideSeen() async {
    final tx = (await _database()).transaction('preferences', idbModeReadOnly);
    final seen = await tx.objectStore('preferences').getObject('welcome-v1');
    await tx.completed;
    return seen == true;
  }

  Future<void> markGuideSeen() async {
    final tx = (await _database()).transaction('preferences', idbModeReadWrite);
    await tx.objectStore('preferences').put(true, 'welcome-v1');
    await tx.completed;
  }

  String _key(int index) =>
      '${manifest!.version}/${manifest!.parts[index].file}';

  Uri _uri(PhotoAtlasPart part) {
    if (baseUri case final base?) return base.resolve(part.file);
    if (kIsWeb &&
        (Uri.base.host == 'localhost' || Uri.base.host == '127.0.0.1') &&
        Uri.base.port == 8782) {
      return Uri.base.resolve('/__italic_photo_atlas__/${part.file}');
    }
    return Uri.parse(PhotoAtlasManifest.downloadBase + part.file);
  }

  Future<void> download() async {
    if (working) return;
    downloading = true;
    _pauseRequested = false;
    error = null;
    notifyListeners();
    final client = clientFactory();
    try {
      await initialize();
      for (final (index, part) in manifest!.parts.indexed) {
        if (_pauseRequested) break;
        if (_installed.contains(index)) continue;
        final timeout = const Duration(seconds: 45);
        final response = await client
            .send(http.Request('GET', _uri(part)))
            .timeout(timeout);
        if (response.statusCode != 200 ||
            (response.contentLength != null &&
                response.contentLength != part.bytes)) {
          throw const FormatException('Download non disponibile');
        }
        final buffer = BytesBuilder(copy: false);
        await for (final chunk in response.stream.timeout(timeout)) {
          if (_pauseRequested) break;
          if (buffer.length + chunk.length > part.bytes) {
            throw const FormatException('Parte troppo grande');
          }
          buffer.add(chunk);
          // Keep the progress indicator smooth without rebuilding on every HTTP packet.
          if (buffer.length - transferred >= 128 * 1024) {
            transferred = buffer.length;
            notifyListeners();
          }
        }
        if (_pauseRequested) break;
        final bytes = buffer.takeBytes();
        if (bytes.length != part.bytes ||
            sha256.convert(bytes).toString() != part.digest) {
          throw const FormatException('Integrità dell’atlante non verificata');
        }
        await _writePart(index, bytes);
        _installed.add(index);
        revision++;
        transferred = 0;
        notifyListeners();
      }
    } catch (_) {
      error =
          'Download interrotto. Verifica rete e spazio libero, poi riprova.';
    } finally {
      client.close();
      transferred = 0;
      downloading = false;
      notifyListeners();
    }
  }

  void pause() => _pauseRequested = true;

  Future<void> remove() async {
    if (working) return;
    removing = true;
    error = null;
    notifyListeners();
    try {
      await initialize();
      if (_useFiles) {
        await clearAtlasFiles();
      } else {
        final tx = (await _database()).transaction('parts', idbModeReadWrite);
        await tx.objectStore('parts').clear();
        await tx.completed;
      }
      _installed.clear();
      _cached = null;
      revision++;
    } catch (_) {
      error = 'Impossibile rimuovere l’atlante. Riprova.';
    } finally {
      removing = false;
      notifyListeners();
    }
  }

  Future<Uint8List?> image(String asset) async {
    await initialize();
    final location = manifest!.locations[asset.split('/').last];
    if (location == null || !_installed.contains(location.$1)) return null;
    final (index, offset, length) = location;
    if (_cached?.$1 != index) _cached = (index, _read(index));
    final data = await _cached!.$2;
    if (data == null || offset + length > data.length) return null;
    return Uint8List.sublistView(data, offset, offset + length);
  }

  Future<Uint8List?> _read(int index) async {
    if (_useFiles) return readAtlasFile(_key(index));
    final tx = (await _database()).transaction('parts', idbModeReadOnly);
    final value = await tx.objectStore('parts').getObject(_key(index));
    await tx.completed;
    return switch (value) {
      Uint8List bytes => bytes,
      List list => Uint8List.fromList(list.cast<int>()),
      _ => null,
    };
  }
}
