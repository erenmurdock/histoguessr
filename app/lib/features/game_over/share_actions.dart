import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'file_download_stub.dart'
    if (dart.library.js_interop) 'file_download_web.dart'
    as download;

/// The three things the share buttons do outside the app. Widget tests
/// replace it with a recording fake.
abstract interface class ShareActions {
  /// Puts [text] on the clipboard.
  Future<void> copyText(String text);

  /// Opens [url] in a new tab/window; false when it could not be opened.
  Future<bool> openUrl(Uri url);

  /// Saves [bytes] as a file named [fileName]; false when it could not.
  Future<bool> savePng(Uint8List bytes, String fileName);
}

class PlatformShareActions implements ShareActions {
  const PlatformShareActions();

  @override
  Future<void> copyText(String text) =>
      Clipboard.setData(ClipboardData(text: text));

  @override
  Future<bool> openUrl(Uri url) => launchUrl(url, webOnlyWindowName: '_blank');

  @override
  Future<bool> savePng(Uint8List bytes, String fileName) =>
      download.downloadBytes(bytes, fileName, 'image/png');
}
