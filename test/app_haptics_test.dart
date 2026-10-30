import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kgka_music_hl/services/app_haptics.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'new users have haptics enabled and explicit opt-out survives reload',
    () async {
      SharedPreferences.setMockInitialValues({});
      await AppHaptics.instance.initialize();
      expect(AppHaptics.instance.enabled, isTrue);

      await AppHaptics.instance.setEnabled(false);
      await AppHaptics.instance.initialize();
      expect(AppHaptics.instance.enabled, isFalse);

      await AppHaptics.instance.setEnabled(true);
      await AppHaptics.instance.initialize();
      expect(AppHaptics.instance.enabled, isTrue);
    },
  );
}
