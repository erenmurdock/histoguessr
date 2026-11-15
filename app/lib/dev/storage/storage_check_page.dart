// Developer-only R2 check page. Exempt from the l10n rule (lib/dev) and never
// shown in production. Loads a synthetic test image for every variant through
// ImageUrlBuilder so CORS / public access can be verified by eye on Flutter Web.
import 'package:flutter/material.dart';

import '../../core/storage/image_url_builder.dart';
import '../../core/storage/image_variant.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';

class StorageCheckPage extends StatelessWidget {
  const StorageCheckPage({
    super.key,
    this.storageKey = defaultTestKey,
    this.builder,
  });

  /// Synthetic test image uploaded by hand to the dev bucket
  /// (content/tools/make_test_images.py). Contains no real information.
  static const String defaultTestKey = '2bf048e7c4bf066e15562520ce5aa071.webp';

  final String storageKey;

  /// Injected in tests; defaults to the dart-define based builder.
  final ImageUrlBuilder? builder;

  ImageUrlBuilder _resolve() => builder ?? ImageUrlBuilder.fromEnvironment();

  @override
  Widget build(BuildContext context) {
    Widget body;
    try {
      final b = _resolve();
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Base: ${b.baseUrl}', style: AppTextStyles.bodySmall),
          for (final v in ImageVariant.values)
            _VariantTile(
              variant: v,
              url: b.urlFor(storageKey, variant: v),
            ),
        ],
      );
    } on Object catch (e) {
      body = Text(
        '$e',
        key: const ValueKey('storage-config-error'),
        style: AppTextStyles.body.copyWith(color: AppColors.danger),
      );
    }
    return Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.s24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('R2 görsel kontrolü', style: AppTextStyles.headline2),
            const SizedBox(height: AppSpacing.s16),
            body,
          ],
        ),
      ),
    );
  }
}

class _VariantTile extends StatelessWidget {
  const _VariantTile({required this.variant, required this.url});

  final ImageVariant variant;
  final Uri url;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.s24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(variant.prefix, style: AppTextStyles.title3),
          const SizedBox(height: AppSpacing.s4),
          SelectableText('$url', style: AppTextStyles.caption),
          const SizedBox(height: AppSpacing.s8),
          Image.network(
            url.toString(),
            key: ValueKey('storage-image-${variant.prefix}'),
            fit: BoxFit.contain,
            loadingBuilder: (context, child, progress) => progress == null
                ? child
                : Text('Yükleniyor…', style: AppTextStyles.body),
            errorBuilder: (context, error, stack) => Text(
              'YÜKLENEMEDİ: $error',
              key: ValueKey('storage-error-${variant.prefix}'),
              style: AppTextStyles.body.copyWith(color: AppColors.danger),
            ),
          ),
        ],
      ),
    );
  }
}
