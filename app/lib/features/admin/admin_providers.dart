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

/// What the image list shows (A8.2b): page position, status / kind filters
/// (null = all) and the trimmed search text ('' = none), for ONE user (same
/// keying rule as above). A record, so equal requests share one cache entry.
typedef AdminImagesKey = ({
  String userId,
  int offset,
  String? status,
  String? kind,
  String query,
});

const int adminPageSize = 50;

/// Search typing pause before the list is asked again.
const Duration adminSearchDebounce = Duration(milliseconds: 300);

/// Search texts longer than this are not sent (the server refuses them with
/// `invalid_query`); the box stops accepting more characters.
const int adminQueryMaxLength = 100;

/// `status` values of the filter chips (null = all statuses).
const List<String?> adminStatusFilters = [null, 'draft', 'review', 'published'];

/// `kind` values of the filter chips (null = all kinds).
const List<String?> adminKindFilters = [null, 'real', 'ai'];

final adminImagesProvider = FutureProvider.autoDispose
    .family<AdminImagePage, AdminImagesKey>(
      (ref, key) => ref
          .watch(gameApiProvider)
          .adminListImages(
            limit: adminPageSize,
            offset: key.offset,
            status: key.status,
            kind: key.kind,
            query: key.query.isEmpty ? null : key.query,
          ),
      retry: (retryCount, error) => null,
    );

/// `admin_pool_stats` for ONE user: the counters above the list.
final adminPoolStatsProvider = FutureProvider.autoDispose
    .family<AdminPoolStats, String>(
      (ref, userId) => ref.watch(gameApiProvider).adminPoolStats(),
      retry: (retryCount, error) => null,
    );

/// Drops every cached admin value (sign-out, MFA step done).
void invalidateAdminProviders(WidgetRef ref) {
  ref.invalidate(adminStatusProvider);
  ref.invalidate(adminImagesProvider);
  ref.invalidate(adminPoolStatsProvider);
}
