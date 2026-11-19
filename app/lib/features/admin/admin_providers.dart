import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/models/admin_models.dart';
import '../../core/providers.dart';

/// Who is signed in, as far as admin data is concerned (A8.1b). A record, so
/// `select` only reacts when the user or the guest/permanent state changes.
/// [known] is false until the auth stream has said anything at all (a signed
/// out user IS known): until then nobody may be judged "not an admin".
typedef AdminActor = ({bool known, String? userId, bool permanent});

final adminActorProvider = Provider.autoDispose<AdminActor>((ref) {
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

/// `get_admin_status` for ONE user. Keyed by the user id and auto-disposed:
/// when the user changes (sign-out, another account) the old instance is
/// gone, so Riverpod's "keep the previous value while reloading" can never
/// show one account's admin data to the next (A8.1b).
final adminStatusProvider = FutureProvider.autoDispose
    .family<AdminStatus, String>(
      (ref, userId) => ref.watch(gameApiProvider).getAdminStatus(),
      retry: (retryCount, error) => null,
    );

/// The admin status of whoever is signed in right now: nobody special (and NO
/// request) for guests and when signed out.
final currentAdminStatusProvider =
    Provider.autoDispose<AsyncValue<AdminStatus>>((ref) {
      final actor = ref.watch(adminActorProvider);
      if (!actor.known) return const AsyncLoading();
      final id = actor.userId;
      if (id == null || !actor.permanent) {
        return const AsyncData(AdminStatus.none);
      }
      return ref.watch(adminStatusProvider(id));
    });

/// One page of `admin_list_images` for one user (same keying rule).
typedef AdminImagesKey = ({String userId, int offset});

const int adminPageSize = 50;

final adminImagesProvider = FutureProvider.autoDispose
    .family<AdminImagePage, AdminImagesKey>(
      (ref, key) => ref
          .watch(gameApiProvider)
          .adminListImages(limit: adminPageSize, offset: key.offset),
      retry: (retryCount, error) => null,
    );

/// Drops every cached admin value (sign-out, MFA step done).
void invalidateAdminProviders(WidgetRef ref) {
  ref.invalidate(adminStatusProvider);
  ref.invalidate(adminImagesProvider);
}
