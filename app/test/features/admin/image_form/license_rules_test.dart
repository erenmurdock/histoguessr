import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/features/admin/image_form/image_form_state.dart';
import 'package:histoguessr/features/admin/image_form/license_rules.dart';

/// Parity with `private.license_allowed` (migration
/// 20261124100000_a8_3_image_authoring.sql): the accepted and refused values
/// below are worked out from that SQL by hand.
void main() {
  const accepted = [
    'Public Domain',
    'public domain',
    'public_domain',
    '  Public   Domain  ',
    'CC0',
    'cc0',
    'CC0 1.0',
    'cc0 1.0',
    'CC BY 4.0',
    'CC BY 3.0',
    'CC BY 2.5',
    'cc  by-sa 3.0',
    'CC BY-SA 4.0',
    ' CC BY 2.5 ',
    'cc by 4.0',
  ];
  const refused = [
    '',
    '   ',
    'CC BY-NC 4.0',
    'CC BY-ND 4.0',
    'CC BY-NC-SA 4.0',
    'CC BY-NC-ND 4.0',
    'CC BY 4',
    'CC BY 10.0',
    'CC BY 4.0.1',
    'CC-BY 4.0',
    'CC BY SA 4.0',
    'CC0 2.0',
    'Public Domain Mark',
    'Standard YouTube License',
    'All rights reserved',
    'CC BY 4.0 NC',
    'CC BY 4.0 nd',
  ];

  test('accepted values', () {
    for (final v in accepted) {
      expect(licenseAllowed(v), isTrue, reason: '"$v"');
    }
  });

  test('refused values', () {
    for (final v in refused) {
      expect(licenseAllowed(v), isFalse, reason: '"$v"');
    }
    expect(licenseAllowed(null), isFalse);
  });

  test('a tab around the value is not trimmed (btrim trims spaces only)', () {
    expect(licenseAllowed('\tCC0'), isFalse);
  });

  test('every licence the form offers is accepted', () {
    for (final v in imageFormLicenses) {
      expect(licenseAllowed(v), isTrue, reason: v);
    }
  });

  test('checkImageForm flags a real photo licence outside the whitelist', () {
    const ok = ImageFormValues(license: 'CC BY 4.0');
    const bad = ImageFormValues(license: 'CC BY-NC 4.0');
    const empty = ImageFormValues();
    const ai = ImageFormValues(kind: 'ai', license: 'CC BY-NC 4.0');
    expect(checkImageForm(ok)[ImageFormField.license], isNull);
    expect(
      checkImageForm(bad)[ImageFormField.license],
      ImageFormIssue.licenseNotAllowed,
    );
    // Empty = "missing", not "not allowed"; AI images carry no licence.
    expect(checkImageForm(empty)[ImageFormField.license], isNull);
    expect(checkImageForm(ai)[ImageFormField.license], isNull);
  });
}
