import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum DistanceUnit { kilometers, miles }

class DistancePreference extends ChangeNotifier {
  DistancePreference({this._preferences});
  static const preferenceKey = 'village_outreach_distance_unit';
  SharedPreferences? _preferences;
  DistanceUnit _unit = DistanceUnit.kilometers;
  DistanceUnit get unit => _unit;
  int _revision = 0;

  Future<void> load() async {
    final revision = _revision;
    try {
      _preferences ??= await SharedPreferences.getInstance();
      if (revision != _revision) return;
      _set(
        _preferences!.getString(preferenceKey) == 'miles'
            ? DistanceUnit.miles
            : DistanceUnit.kilometers,
      );
    } catch (_) {
      // Keep the current selection if storage is unavailable.
    }
  }

  Future<void> select(DistanceUnit unit) async {
    final revision = ++_revision;
    _set(unit);
    try {
      _preferences ??= await SharedPreferences.getInstance();
      if (revision == _revision) {
        await _preferences!.setString(preferenceKey, unit.name);
      }
    } catch (_) {
      // Keep the current session usable if storage fails.
    }
  }

  void _set(DistanceUnit unit) {
    if (_unit == unit) return;
    _unit = unit;
    notifyListeners();
  }

  @override
  void dispose() {
    _revision++;
    super.dispose();
  }
}

class DistancePreferenceScope extends InheritedNotifier<DistancePreference> {
  const DistancePreferenceScope({
    super.key,
    required DistancePreference controller,
    required super.child,
  }) : super(notifier: controller);

  static DistancePreference? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<DistancePreferenceScope>()
      ?.notifier;
}

/// Display only: never pass a converted value to a radius_km API parameter.
String formatDistance(
  double kilometers,
  DistanceUnit unit, {
  bool radius = false,
}) {
  final value = unit == DistanceUnit.miles ? kilometers * 0.621371 : kilometers;
  final formatted = value.toStringAsFixed(
    radius && unit == DistanceUnit.miles ? 2 : 1,
  );
  final number = radius && formatted.endsWith('.0')
      ? formatted.substring(0, formatted.length - 2)
      : formatted;
  return '$number ${unit == DistanceUnit.miles ? 'mi' : 'km'}';
}
