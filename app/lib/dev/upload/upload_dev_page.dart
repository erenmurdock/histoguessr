// Developer-only page for DEV_PAGE=upload (A8.3b): pick an image, let the
// browser prepare it, send it to the admin-upload Edge Function and show the
// result (upload id, storage key, thumb preview). Not the admin form (A8.3c);
// exempt from the l10n rule; never part of a build without
// --dart-define=DEV_PAGE=upload (see main.dart).
//
// Sign in as an admin and pass MFA first (/giris?donus=/admin), then open /.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/supabase_init.dart';
import '../../core/api/game_error.dart';
import '../../core/providers.dart';
import '../../core/storage/image_variant.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/upload/upload_error.dart';
import '../../l10n/admin_l10n.dart';
import '../../l10n/app_localizations.dart';
import '../../core/upload/file_pick.dart';

class UploadDevBootstrap extends StatefulWidget {
  const UploadDevBootstrap({super.key});

  @override
  State<UploadDevBootstrap> createState() => _UploadDevBootstrapState();
}

class _UploadDevBootstrapState extends State<UploadDevBootstrap> {
  late final Future<void> _ready = ensureSupabaseInitialized();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: _ready,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Scaffold(
            backgroundColor: AppColors.background,
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (snap.hasError) {
          return Scaffold(
            backgroundColor: AppColors.background,
            body: Padding(
              padding: const EdgeInsets.all(AppSpacing.s24),
              child: Text(
                '${snap.error}',
                style: AppTextStyles.body.copyWith(color: AppColors.danger),
              ),
            ),
          );
        }
        return const UploadDevPage();
      },
    );
  }
}

class UploadDevPage extends ConsumerStatefulWidget {
  const UploadDevPage({super.key});

  @override
  ConsumerState<UploadDevPage> createState() => _UploadDevPageState();
}

class _UploadDevPageState extends ConsumerState<UploadDevPage> {
  String _status = 'Yönetici durumu okunmadı.';
  String _output = 'Önce "Durumu oku", sonra "Dosya seç ve yükle".';
  bool _isError = false;
  bool _busy = false;
  Uri? _preview;

  Future<void> _readStatus() async {
    setState(() => _busy = true);
    try {
      final s = await ref.read(gameApiProvider).getAdminStatus();
      if (!mounted) return;
      setState(() {
        _status =
            'admin=${s.isAdmin}  mfa_kayitli=${s.mfaEnrolled}  aal=${s.aal ?? '-'}'
            '${s.isAdmin && s.aal == 'aal2' ? '  (yükleme yapılabilir)' : '  (önce /giris?donus=/admin ve MFA)'}';
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() => _status = 'Durum HATASI: ${GameError.fromException(e)}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickAndUpload() async {
    final picked = await pickImageFile();
    if (picked == null || !mounted) return;
    setState(() {
      _busy = true;
      _preview = null;
      _isError = false;
      _output = '${picked.name} (${picked.bytes.length} bayt) hazırlanıyor…';
    });
    final watch = Stopwatch()..start();
    try {
      final result = await ref
          .read(imageUploadServiceProvider)
          .upload(picked.bytes);
      if (!mounted) return;
      setState(() {
        _output =
            '${picked.name}\n'
            'upload_id: ${result.uploadId}\n'
            'storage_key: ${result.storageKey}\n'
            'boyut: ${result.width} x ${result.height}\n'
            'süre: ${watch.elapsedMilliseconds} ms';
        _preview = ref
            .read(imageUrlBuilderProvider)
            .urlFor(result.storageKey, variant: ImageVariant.thumb);
      });
    } on ImageUploadError catch (e) {
      if (!mounted) return;
      final l = AppLocalizations.of(context);
      setState(() {
        _isError = true;
        _output = 'HATA kod=${e.code}\n${l.adminUploadErrorMessage(e.code)}';
      });
      // Browser-side refusals (nothing was sent): show why.
      final report = await ref
          .read(imageUploadServiceProvider)
          .diagnose(picked.bytes);
      if (!mounted) return;
      setState(
        () => _output = '$_output\n\nTANILAMA (dosya içeriği yok):\n$report',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.s24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Görsel yükleme (dev, A8.3b)',
              style: AppTextStyles.headline2,
            ),
            const SizedBox(height: AppSpacing.s8),
            Text(_status, style: AppTextStyles.body),
            const SizedBox(height: AppSpacing.s16),
            Wrap(
              spacing: AppSpacing.s8,
              runSpacing: AppSpacing.s8,
              children: [
                FilledButton.tonal(
                  onPressed: _busy ? null : _readStatus,
                  child: const Text('Durumu oku'),
                ),
                FilledButton.tonal(
                  onPressed: _busy ? null : _pickAndUpload,
                  child: const Text('Dosya seç ve yükle'),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.s16),
            SelectableText(
              _output,
              style: AppTextStyles.body.copyWith(
                color: _isError ? AppColors.danger : AppColors.textPrimary,
              ),
            ),
            if (_preview != null) ...[
              const SizedBox(height: AppSpacing.s16),
              Image.network(_preview.toString(), height: 160),
            ],
          ],
        ),
      ),
    );
  }
}
