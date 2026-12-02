import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

const atlasFilesSupported = true;
Future<Directory> _folder() async =>
    Directory('${(await getApplicationSupportDirectory()).path}/photo_atlas');

Future<File> _file(String key) async {
  if (!RegExp(r'^[a-f0-9]{16}/italic-atlas-[0-9]{2}\.bin$').hasMatch(key)) {
    throw ArgumentError.value(key);
  }
  return File('${(await _folder()).path}/${key.replaceAll('/', '_')}');
}

Future<Set<String>> atlasFileKeys() async {
  final folder = await _folder();
  if (!await folder.exists()) return {};
  return {
    await for (final entity in folder.list(followLinks: false))
      if (entity is File && entity.path.endsWith('.bin'))
        entity.uri.pathSegments.last.replaceFirst('_', '/'),
  };
}

Future<Uint8List?> readAtlasFile(String key) async {
  final file = await _file(key);
  return await file.exists() ? file.readAsBytes() : null;
}

Future<void> writeAtlasFile(String key, Uint8List bytes) async {
  final file = await _file(key);
  await file.parent.create(recursive: true);
  final partial = File('${file.path}.partial');
  await partial.writeAsBytes(bytes, flush: true);
  await partial.rename(file.path);
}

Future<void> clearAtlasFiles() async {
  final folder = await _folder();
  if (await folder.exists()) await folder.delete(recursive: true);
}
