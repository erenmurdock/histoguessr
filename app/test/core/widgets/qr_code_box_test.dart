import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/theme/app_sizes.dart';
import 'package:histoguessr/core/theme/app_theme.dart';
import 'package:histoguessr/core/widgets/qr_code_box.dart';
import 'package:qr_flutter/qr_flutter.dart';

const String _uri =
    'otpauth://totp/HistoGuessr:admin%40example.com?secret=JBSWY3DPEHPK3PXP'
    '&issuer=HistoGuessr';

Future<void> _pump(WidgetTester tester, {String data = _uri}) =>
    tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          body: Center(
            child: QrCodeBox(data: data, semanticLabel: 'QR code'),
          ),
        ),
      ),
    );

void main() {
  group('moduleSizeFor', () {
    test('every real code version ends up at least 200 px wide', () {
      // QR versions 1..40 have 21..177 modules per side.
      for (var version = 1; version <= 40; version++) {
        final modules = version * 4 + 17;
        final m = QrCodeBox.moduleSizeFor(modules);
        final side = m * (modules + 2 * AppSizes.qrQuietZoneModules);
        expect(side, greaterThanOrEqualTo(200), reason: 'version $version');
        expect(m, greaterThanOrEqualTo(1));
      }
    });

    test('a whole number of pixels, as small as possible', () {
      expect(QrCodeBox.moduleSizeFor(37), 5); // 5 * 45 = 225
      expect(QrCodeBox.moduleSizeFor(21), 7); // 7 * 29 = 203
      expect(QrCodeBox.moduleSizeFor(177), 2); // 1 px would give only 185
    });
  });

  testWidgets('black modules on white, whatever the (dark) theme', (
    tester,
  ) async {
    await _pump(tester);
    final view = tester.widget<QrImageView>(find.byType(QrImageView));
    expect(view.backgroundColor, const Color(0xFFFFFFFF));
    expect(view.eyeStyle.color, const Color(0xFF000000));
    expect(view.dataModuleStyle.color, const Color(0xFF000000));
    expect(view.eyeStyle.eyeShape, QrEyeShape.square);
    expect(view.dataModuleStyle.dataModuleShape, QrDataModuleShape.square);
  });

  testWidgets('quiet zone is exactly four modules on every side', (
    tester,
  ) async {
    await _pump(tester);
    final modules = QrCode.fromData(
      data: _uri,
      errorCorrectLevel: QrErrorCorrectLevel.M,
    ).moduleCount;
    final m = QrCodeBox.moduleSizeFor(modules);
    final view = tester.widget<QrImageView>(find.byType(QrImageView));
    expect(view.padding, EdgeInsets.all((m * 4).toDouble()));
    expect(view.size, (m * (modules + 8)).toDouble());
    expect(tester.getSize(find.byType(QrImageView)).width, view.size);
  });

  testWidgets('at least 200 x 200 and square', (tester) async {
    await _pump(tester);
    final size = tester.getSize(find.byType(QrCodeBox));
    expect(size.width, greaterThanOrEqualTo(200));
    expect(size.width, size.height);
  });

  testWidgets('a short and a long payload both stay above 200 px', (
    tester,
  ) async {
    for (final data in ['otpauth://totp/x?secret=ABCD', _uri * 3]) {
      await _pump(tester, data: data);
      final size = tester.getSize(find.byType(QrCodeBox));
      expect(
        size.width,
        greaterThanOrEqualTo(200),
        reason: data.length.toString(),
      );
    }
  });

  testWidgets('a screen reader gets one label, never the secret', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pump(tester);
    expect(find.bySemanticsLabel('QR code'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('JBSWY3')), findsNothing);
    handle.dispose();
  });
}
