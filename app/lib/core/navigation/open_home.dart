import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'open_home_stub.dart'
    if (dart.library.js_interop) 'open_home_web.dart'
    as impl;

/// Opens the static home page `/` (A12.4b: the PastPin logo). It is not part
/// of the Flutter app, so this is a full page load, never go_router. Tests
/// inject a fake.
final openHomeProvider = Provider<void Function()>((ref) => impl.openHome);
