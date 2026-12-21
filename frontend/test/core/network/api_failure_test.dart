import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:village_outreach/core/localization/app_language.dart';
import 'package:village_outreach/core/network/api_failure.dart';

void main() {
  test('only temporary failures allow retention of loaded data', () {
    const recoverable = {
      ApiFailure.connection,
      ApiFailure.timeout,
      ApiFailure.unavailable,
      ApiFailure.rateLimited,
    };
    for (final failure in ApiFailure.values) {
      expect(failure.canRetainLoadedData, recoverable.contains(failure));
    }
  });

  test('retained result and read-only guidance is localized', () {
    final en = AppStrings('en');
    final es = AppStrings('es');
    expect(
      en.retainedResultsNotice,
      'Showing previously loaded results. They may be out of date.',
    );
    expect(
      es.retainedResultsNotice,
      'Se muestran resultados cargados anteriormente. Es posible que estén desactualizados.',
    );
    expect(
      es.retainedNotificationsReadOnly,
      'Actualiza la lista antes de abrir notificaciones.',
    );
  });

  test('classifies transport and unsuccessful HTTP responses', () {
    expect(
      ApiFailure.fromError(TimeoutException('private')),
      ApiFailure.timeout,
    );
    expect(
      ApiFailure.fromError(http.ClientException('private')),
      ApiFailure.connection,
    );
    const cases = {
      400: ApiFailure.invalidInput,
      401: ApiFailure.unauthenticated,
      403: ApiFailure.forbidden,
      404: ApiFailure.notFound,
      408: ApiFailure.timeout,
      409: ApiFailure.conflict,
      422: ApiFailure.invalidInput,
      429: ApiFailure.rateLimited,
      500: ApiFailure.unavailable,
      503: ApiFailure.unavailable,
      504: ApiFailure.timeout,
    };
    for (final entry in cases.entries) {
      expect(
        ApiFailure.fromError(
          RequestApiException('private', statusCode: entry.key),
        ),
        entry.value,
      );
    }
    expect(ApiFailure.fromError(StateError('private')), ApiFailure.unexpected);
  });

  test('every category has distinct fixed English and Spanish copy', () {
    final en = AppStrings('en');
    final es = AppStrings('es');
    for (final failure in ApiFailure.values) {
      expect(en.apiFailureMessage(failure), isNotEmpty);
      expect(es.apiFailureMessage(failure), isNotEmpty);
      expect(
        en.apiFailureMessage(failure),
        isNot(es.apiFailureMessage(failure)),
      );
    }
    expect(
      es.apiFailureMessage(ApiFailure.timeout),
      'El servicio tardó demasiado en responder. Inténtalo de nuevo.',
    );
  });
}
