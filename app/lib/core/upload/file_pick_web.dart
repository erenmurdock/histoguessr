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

/// Hidden `<input type="file">` (optionally `multiple`); the files are kept as
/// handles and read on demand.
Future<List<PickedFileHandle>> pickFiles({
  required String accept,
  required bool multiple,
}) {
  final completer = Completer<List<PickedFileHandle>>();
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..accept = accept
    ..multiple = multiple;

  input.addEventListener(
    'change',
    ((web.Event _) {
      final list = input.files;
      final out = <PickedFileHandle>[];
      if (list != null) {
        for (var i = 0; i < list.length; i++) {
          final file = list.item(i);
          if (file == null) continue;
          out.add(
            PickedFileHandle(
              name: file.name,
              size: file.size,
              read: (maxBytes) async {
                final blob = maxBytes == null ? file : file.slice(0, maxBytes);
                final buffer = await blob.arrayBuffer().toDart;
                return buffer.toDart.asUint8List();
              },
            ),
          );
        }
      }
      if (!completer.isCompleted) completer.complete(out);
    }).toJS,
  );
  input.addEventListener(
    'cancel',
    ((web.Event _) {
      if (!completer.isCompleted) completer.complete(const []);
    }).toJS,
  );
  input.click();
  return completer.future;
}
