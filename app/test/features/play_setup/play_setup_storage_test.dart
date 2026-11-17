import 'package:flutter_test/flutter_test.dart';
import 'package:histoguessr/features/play_setup/play_setup_state.dart';
import 'package:histoguessr/features/play_setup/play_setup_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const storage = SharedPrefsPlaySetupStorage();

  test('nothing saved: null', () async {
    SharedPreferences.setMockInitialValues({});
    expect(await storage.load(), isNull);
  });

  test('save then load', () async {
    SharedPreferences.setMockInitialValues({});
    const s = PlaySetup(
      eraIds: ['ancient'],
      regionId: 'asia',
      kind: PlayKind.real,
      time: PlayTime.twoMinutes,
    );
    await storage.save(s);
    expect(await storage.load(), s);
  });

  test('a broken saved value gives null instead of throwing', () async {
    SharedPreferences.setMockInitialValues({
      SharedPrefsPlaySetupStorage.key: '{broken',
    });
    expect(await storage.load(), isNull);
  });

  test('a value of the wrong type gives null instead of throwing', () async {
    SharedPreferences.setMockInitialValues({
      SharedPrefsPlaySetupStorage.key: 42,
    });
    expect(await storage.load(), isNull);
  });
}
