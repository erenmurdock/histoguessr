import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/app/app_router.dart';
import 'package:histoguessr/core/api/models/admin_models.dart';
import 'package:histoguessr/features/admin/admin_gate.dart';

AdminStatus s({
  bool admin = true,
  bool enrolled = true,
  String? aal = 'aal2',
}) => AdminStatus(isAdmin: admin, mfaEnrolled: enrolled, aal: aal);

void main() {
  group('adminGateDecision', () {
    test('no status or not an admin: leave', () {
      expect(adminGateDecision(null), AdminGateDecision.notAdmin);
      expect(adminGateDecision(AdminStatus.none), AdminGateDecision.notAdmin);
      expect(
        adminGateDecision(s(admin: false, enrolled: false, aal: 'aal1')),
        AdminGateDecision.notAdmin,
      );
      // Flags of a non-admin never matter.
      expect(adminGateDecision(s(admin: false)), AdminGateDecision.notAdmin);
    });

    test('admin without a verified factor: enrol', () {
      expect(
        adminGateDecision(s(enrolled: false, aal: 'aal1')),
        AdminGateDecision.mfaEnroll,
      );
      expect(
        adminGateDecision(s(enrolled: false, aal: null)),
        AdminGateDecision.mfaEnroll,
      );
    });

    test('admin with a factor but below aal2: enter the code', () {
      expect(adminGateDecision(s(aal: 'aal1')), AdminGateDecision.mfaVerify);
      expect(adminGateDecision(s(aal: null)), AdminGateDecision.mfaVerify);
      expect(adminGateDecision(s(aal: 'AAL2')), AdminGateDecision.mfaVerify);
    });

    test('admin with aal2: in', () {
      expect(adminGateDecision(s()), AdminGateDecision.allow);
    });
  });

  test('redirect targets', () {
    expect(adminGateRedirect(AdminGateDecision.allow), isNull);
    expect(adminGateRedirect(AdminGateDecision.mfaEnroll), '/admin/mfa');
    expect(adminGateRedirect(AdminGateDecision.mfaVerify), '/admin/mfa');
    expect(adminGateRedirect(AdminGateDecision.notAdmin), AppRoutes.home);
  });
}
