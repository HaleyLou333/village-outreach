import 'package:flutter_test/flutter_test.dart';
import 'package:village_outreach/features/home/zip_code_service.dart';

void main() {
  test(
    'ZIP validation preserves leading zeros and rejects malformed input',
    () {
      expect(ZipCodeService.isValid('02108'), isTrue);
      expect(ZipCodeService.isValid('32801'), isTrue);
      for (final zip in ['', '1234', '123456', 'ABCDE', '1234a']) {
        expect(ZipCodeService.isValid(zip), isFalse);
      }
    },
  );
}
