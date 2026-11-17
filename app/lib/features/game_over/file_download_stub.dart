import 'dart:typed_data';

/// Non-web build: there is no browser download. Returns false.
Future<bool> downloadBytes(
  Uint8List bytes,
  String fileName,
  String mimeType,
) async => false;
