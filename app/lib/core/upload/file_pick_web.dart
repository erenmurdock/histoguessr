import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'file_pick.dart';

/// Hidden `<input type="file">`; resolves on change or on cancel.
Future<PickedFile?> pickImageFile() {
  final completer = Completer<PickedFile?>();
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..accept = 'image/*';

  input.addEventListener(
    'change',
    ((web.Event _) {
      final file = input.files?.item(0);
      if (file == null) {
        if (!completer.isCompleted) completer.complete(null);
        return;
      }
      file.arrayBuffer().toDart.then(
        (buffer) {
          if (!completer.isCompleted) {
            completer.complete(
              PickedFile(file.name, buffer.toDart.asUint8List()),
            );
          }
        },
        onError: (Object _) {
          if (!completer.isCompleted) completer.complete(null);
        },
      );
    }).toJS,
  );
  input.addEventListener(
    'cancel',
    ((web.Event _) {
      if (!completer.isCompleted) completer.complete(null);
    }).toJS,
  );
  input.click();
  return completer.future;
}
