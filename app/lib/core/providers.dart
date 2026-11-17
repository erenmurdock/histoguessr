import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import 'api/game_api.dart';
import 'api/supabase_game_api.dart';
import 'auth/auth_gateway.dart';
import 'config/supabase_config.dart';
import 'storage/image_url_builder.dart';

/// Validated at start-up; overridden in `main` (throws if used un-overridden).
final supabaseConfigProvider = Provider<SupabaseConfig>(
  (ref) => SupabaseConfig.fromEnvironment(),
);

/// Needs `Supabase.initialize` to have run; tests override [authGatewayProvider]
/// and [gameApiProvider] instead.
final supabaseClientProvider = Provider<sb.SupabaseClient>(
  (ref) => sb.Supabase.instance.client,
);

final authGatewayProvider = Provider<AuthGateway>(
  (ref) => SupabaseAuthGateway(ref.watch(supabaseClientProvider).auth),
);

/// Current session; signs in anonymously first when there is none.
final sessionProvider = FutureProvider<SessionInfo>(
  (ref) => ensureSession(ref.watch(authGatewayProvider)),
);

final gameApiProvider = Provider<GameApi>(
  (ref) => SupabaseGameApi.fromClient(ref.watch(supabaseClientProvider)),
);

final imageUrlBuilderProvider = Provider<ImageUrlBuilder>(
  (ref) => ImageUrlBuilder.fromEnvironment(),
);
