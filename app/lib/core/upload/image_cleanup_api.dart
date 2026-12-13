import 'package:supabase_flutter/supabase_flutter.dart' as sb;

/// What one run of the cleanup function did (A8.5).
class ImageCleanupResult {
  const ImageCleanupResult({required this.deleted, required this.failed});

  /// Images whose two R2 objects were removed.
  final int deleted;

  /// Images whose files are still queued (tried again by the next run).
  final int failed;
}

/// Asks the `admin-file-cleanup` Edge Function to remove the R2 files of
/// deleted draft images (A8.5). The function takes the keys from the database
/// queue and checks the admin session itself; nothing is sent from here.
///
/// Best effort by design: the images are already gone from the database and
/// the keys stay queued, so a failure here only delays the cleanup. [run]
/// never throws; it returns null when the call did not work. Tests use a fake.
abstract interface class ImageCleanupApi {
  Future<ImageCleanupResult?> run();
}

/// One call without a body; the signature of `FunctionsClient.invoke` it needs.
typedef CleanupInvoker = Future<sb.FunctionResponse> Function(
  String functionName,
);

class SupabaseImageCleanupApi implements ImageCleanupApi {
  const SupabaseImageCleanupApi(this._invoke);

  /// The Supabase client adds the signed-in user's JWT and the apikey.
  factory SupabaseImageCleanupApi.fromClient(sb.SupabaseClient client) =>
      SupabaseImageCleanupApi((name) => client.functions.invoke(name));

  static const functionName = 'admin-file-cleanup';

  final CleanupInvoker _invoke;

  @override
  Future<ImageCleanupResult?> run() async {
    try {
      final response = await _invoke(functionName);
      final data = response.data;
      if (data is Map && data['deleted'] is int && data['failed'] is int) {
        return ImageCleanupResult(
          deleted: data['deleted'] as int,
          failed: data['failed'] as int,
        );
      }
      return null;
    } on Object {
      // CORS, network, a refusal, a missing deployment: all the same here.
      return null;
    }
  }
}
