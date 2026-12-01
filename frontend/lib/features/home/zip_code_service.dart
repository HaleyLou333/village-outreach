import 'package:geocoding/geocoding.dart';

import '../requests/screens/request_form_screen.dart';

abstract class ZipCodeRepository {
  Future<RequestArea> lookup(String zip);
}

class ZipCodeService implements ZipCodeRepository {
  static bool isValid(String zip) => RegExp(r'^[0-9]{5}$').hasMatch(zip);

  @override
  Future<RequestArea> lookup(String zip) async {
    if (!isValid(zip)) throw ArgumentError('Invalid ZIP code');
    final locations = await locationFromAddress('$zip, United States')
        .timeout(const Duration(seconds: 15));
    if (locations.isEmpty) throw StateError('ZIP not found');
    final location = locations.first;
    final places = await placemarkFromCoordinates(
      location.latitude,
      location.longitude,
    ).timeout(const Duration(seconds: 15));
    final matching = places.where(
      (place) => place.postalCode == zip && place.isoCountryCode == 'US',
    );
    if (matching.isEmpty) throw StateError('ZIP could not be verified');
    final place = matching.first;
    final name = [
      place.locality,
      place.administrativeArea,
      zip,
    ].whereType<String>().where((part) => part.isNotEmpty).join(', ');
    return RequestArea(name, location.latitude, location.longitude);
  }
}
