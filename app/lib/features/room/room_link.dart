import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/app_config.dart';

/// Where an invitation points: the public address, or the page's own while
/// the app runs on this computer (or no address is set).
Uri roomLinkBase({required String publicUrl, required Uri page}) {
  final set = Uri.tryParse(publicUrl.trim());
  final usable = set != null && set.hasScheme && set.host.isNotEmpty;
  final local = page.host == 'localhost' || page.host == '127.0.0.1';
  final from = usable && !local ? set : page;
  return Uri(
    scheme: from.scheme,
    host: from.host,
    port: from.hasPort ? from.port : null,
  );
}

final roomLinkBaseProvider = Provider<Uri>(
  (ref) => roomLinkBase(publicUrl: AppConfig.publicUrlEnv, page: Uri.base),
);

/// `https://pastpin.app/oda/ABC234`.
Uri roomLink(Uri base, String code) => base.replace(path: '/oda/$code');

/// `pastpin.app/oda`, shown above the code.
String roomAddress(Uri base) => '${base.authority}/oda';

/// Opens WhatsApp with [text] ready to send.
Uri whatsAppLink(String text) => Uri.https('wa.me', '/', {'text': text});
