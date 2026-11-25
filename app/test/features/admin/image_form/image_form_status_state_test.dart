import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/core/api/models/admin_models.dart';
import 'package:histoguessr/features/admin/image_form/image_form_state.dart';

void main() {
  group('visibleShareInGameFrame (3:2 game frame, cover crop)', () {
    test('3:2 shows everything; 4:3 and 16:9 are fine', () {
      expect(visibleShareInGameFrame(1500, 1000), closeTo(1, 1e-9));
      expect(visibleShareInGameFrame(1600, 1200), closeTo(0.889, 0.001));
      expect(visibleShareInGameFrame(1600, 900), closeTo(0.844, 0.001));
      expect(ratioWarning(1600, 1200), isFalse);
      expect(ratioWarning(1600, 900), isFalse);
      expect(ratioWarning(1600, 1067), isFalse);
    });

    test('square, portrait and wide panoramas warn', () {
      expect(visibleShareInGameFrame(1600, 1600), closeTo(0.667, 0.001));
      expect(visibleShareInGameFrame(900, 1600), closeTo(0.375, 0.001));
      expect(visibleShareInGameFrame(3200, 1600), closeTo(0.75, 0.001));
      expect(ratioWarning(1600, 1600), isTrue);
      expect(ratioWarning(900, 1600), isTrue);
      expect(ratioWarning(3200, 1600), isTrue);
    });

    test('the edges sit at 1.2 and 1.875 (80 % visible)', () {
      expect(ratioWarning(1200, 1000), isFalse); // r = 1.2 → exactly 0.8
      expect(ratioWarning(1190, 1000), isTrue);
      expect(ratioWarning(1875, 1000), isFalse);
      expect(ratioWarning(1900, 1000), isTrue);
    });

    test('zero sizes never warn', () {
      expect(ratioWarning(0, 0), isFalse);
    });
  });

  group('publishRuleCodes', () {
    test('real photos list the licence, AI images the historical checks', () {
      final real = publishRuleCodes('real');
      final ai = publishRuleCodes('ai');
      expect(real, contains(AdminPublishProblem.licenseNotAllowed));
      expect(real, isNot(contains(AdminPublishProblem.aiChecksMissing)));
      expect(ai, contains(AdminPublishProblem.aiChecksMissing));
      expect(ai, isNot(contains(AdminPublishProblem.licenseNotAllowed)));
      for (final list in [real, ai]) {
        expect(list, hasLength(6));
        expect(list.toSet(), hasLength(6));
        expect(list, contains(AdminPublishProblem.hintsMissing));
        expect(list, contains(AdminPublishProblem.storyMissing));
        expect(list, contains(AdminPublishProblem.resolutionTooLow));
        expect(list, contains(AdminPublishProblem.answerMissing));
        expect(list, contains(AdminPublishProblem.archived));
      }
    });
  });
}
