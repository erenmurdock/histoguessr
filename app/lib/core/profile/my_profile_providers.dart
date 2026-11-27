import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/models/identity_models.dart';
import '../providers.dart';

/// Who is signed in, as far as the own profile row is concerned (A11.0a).
/// A record, so `select` only reacts when the user or the guest / permanent
/// state changes. [known] is false until the auth stream said anything.
typedef ProfileActor = ({bool known, String? userId, bool permanent});

final profileActorProvider = Provider.autoDispose<ProfileActor>((ref) {
  return ref.watch(
    authSnapshotProvider.select((s) {
      final v = s.value;
      return (
        known: s.hasValue,
        userId: v?.userId,
        permanent: v != null && !v.isAnonymous,
      );
    }),
  );
});

/// The own `profiles` row of ONE user, keyed by the user id and
/// auto-disposed (one account's data can never show for the next one; same
/// rule as the admin providers). No automatic retry.
final myProfileProvider = FutureProvider.autoDispose.family<MyProfile?, String>(
  (ref, userId) => ref.watch(gameApiProvider).getMyProfile(),
  retry: (retryCount, error) => null,
);

/// The own profile of whoever is signed in: null (and NO request) for a
/// guest or when signed out; loading while the auth state is unknown.
final currentMyProfileProvider = Provider.autoDispose<AsyncValue<MyProfile?>>((
  ref,
) {
  final actor = ref.watch(profileActorProvider);
  if (!actor.known) return const AsyncLoading();
  final id = actor.userId;
  if (id == null || !actor.permanent) return const AsyncData(null);
  return ref.watch(myProfileProvider(id));
});
