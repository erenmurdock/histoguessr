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
