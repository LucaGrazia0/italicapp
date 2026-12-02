import 'dart:typed_data';

const atlasFilesSupported = false;
Future<Set<String>> atlasFileKeys() async =>
    throw UnsupportedError('Atlas files');
Future<Uint8List?> readAtlasFile(String key) async =>
    throw UnsupportedError('Atlas files');
Future<void> writeAtlasFile(String key, Uint8List bytes) async =>
    throw UnsupportedError('Atlas files');
Future<void> clearAtlasFiles() async => throw UnsupportedError('Atlas files');
