import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:village_outreach/core/preferences/distance_preference.dart';
import 'package:village_outreach/core/localization/app_language.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'distance conversion is display only and radius labels are consistent',
    () {
      expect(formatDistance(10, DistanceUnit.miles), '6.2 mi');
      expect(formatDistance(10, DistanceUnit.kilometers), '10.0 km');
      final en = AppStrings('en', distanceUnit: DistanceUnit.miles);
      final es = AppStrings('es', distanceUnit: DistanceUnit.miles);
      expect(en.withinKm(25), 'Within 15.53 mi');
      expect(es.withinKm(25), 'A 15.53 mi o menos');
      expect(en.publicShowingNearby(25), 'Showing resources within 15.53 mi');
      expect(es.distanceAway(2), 'A 1.2 mi');
      expect(en.distanceAway(null), en.distanceUnavailable);
    },
  );
  test(
    'unit survives controller recreation and defaults to kilometers',
    () async {
      SharedPreferences.setMockInitialValues({});
      final first = DistancePreference();
      await first.load();
      expect(first.unit, DistanceUnit.kilometers);
      await first.select(DistanceUnit.miles);
      first.dispose();
      final second = DistancePreference();
      await second.load();
      expect(second.unit, DistanceUnit.miles);
      await second.select(DistanceUnit.kilometers);
      second.dispose();
      final third = DistancePreference();
      await third.load();
      expect(third.unit, DistanceUnit.kilometers);
      third.dispose();
    },
  );
}
