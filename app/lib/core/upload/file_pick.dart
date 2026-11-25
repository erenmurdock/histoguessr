import 'dart:typed_data';

import 'file_pick_stub.dart'
    if (dart.library.js_interop) 'file_pick_web.dart'
    as platform;

/// A file the developer chose (dev page only).
class PickedFile {
  const PickedFile(this.name, this.bytes);

  final String name;
  final Uint8List bytes;
}

/// Opens the browser's file chooser for one image; null when cancelled or
/// outside the browser.
Future<PickedFile?> pickImageFile() => platform.pickImageFile();

/// A file chosen in a multi-file chooser (A8.4): only the name and size are
/// known up front; the bytes are read on demand so 100 large photos never sit
/// in memory together.
class PickedFileHandle {
  const PickedFileHandle({
    required this.name,
    required this.size,
    required this._read,
  });

  final String name;
  final int size;
  final Future<Uint8List> Function(int? maxBytes) _read;

  /// The whole file.
  Future<Uint8List> readBytes() => _read(null);

  /// At most the first [maxBytes] bytes.
  Future<Uint8List> readPrefix(int maxBytes) => _read(maxBytes);
}

/// Opens the browser's chooser for several images; empty when cancelled or
/// outside the browser.
Future<List<PickedFileHandle>> pickImageFiles() =>
    platform.pickFiles(accept: 'image/*', multiple: true);

/// Opens the chooser for one CSV file; empty when cancelled.
Future<List<PickedFileHandle>> pickCsvFile() =>
    platform.pickFiles(accept: '.csv,text/csv', multiple: false);
