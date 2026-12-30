import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';
import 'package:vedika_sdk/vedika_sdk.dart';

http.Response _json(int status, Object body, {Map<String, String>? headers}) =>
    http.Response(jsonEncode(body), status,
        headers: {'content-type': 'application/json', ...?headers});

VedikaClient _client(MockClient mock) =>
    VedikaClient(apiKey: 'vk_test_x', httpClient: mock);

void main() {
  test('a reply that starts and then goes silent ends at the time limit',
      () async {
    final silent = StreamController<List<int>>();
    addTearDown(silent.close);
    final client = VedikaClient(
        apiKey: 'vk_test_x',
        timeout: const Duration(milliseconds: 50),
        httpClient: MockClient.streaming((_, __) async {
          silent.add(utf8.encode('{"success":'));
          return http.StreamedResponse(silent.stream, 200);
        }));
    await expectLater(client.astrology.horoscope('leo'),
        throwsA(isA<TimeoutException>()));
  }, timeout: const Timeout(Duration(seconds: 5)));

  group('402 insufficient balance', () {
    test('is typed with required, available and deficit and is not retried',
        () async {
      var calls = 0;
      final client = _client(MockClient((_) async {
        calls++;
        return _json(402, {
          'success': false,
          'error': 'Insufficient balance',
          'code': 'INSUFFICIENT_BALANCE',
          'wallet': {'required': 0.5, 'available': 0.12, 'deficit': 0.38},
          'purchaseUrl': 'https://vedika.io/dashboard/billing',
        });
      }));
      await expectLater(
        client.astrology.birthChart(const BirthDetails(
            datetime: '1990-06-15T10:30:00', latitude: 18.5, longitude: 73.8)),
        throwsA(isA<VedikaInsufficientCredits>()
            .having((e) => e.code, 'code', 'INSUFFICIENT_BALANCE')
            .having((e) => e.required, 'required', 0.5)
            .having((e) => e.available, 'available', 0.12)
            .having((e) => e.deficit, 'deficit', 0.38)
            .having((e) => e.purchaseUrl, 'purchaseUrl',
                'https://vedika.io/dashboard/billing')),
      );
      expect(calls, 1);
      client.dispose();
    });

    test('tolerates a body with no wallet block', () async {
      final client =
          _client(MockClient((_) async => _json(402, {'error': 'no funds'})));
      await expectLater(
        client.get('/v2/anything'),
        throwsA(isA<VedikaInsufficientCredits>()
            .having((e) => e.required, 'required', isNull)
            .having((e) => e.deficit, 'deficit', isNull)),
      );
      client.dispose();
    });
  });

  group('429 is decided by the body code, not by headers', () {
    test('DAILY_LIMIT_EXCEEDED is not retryable', () async {
      var calls = 0;
      final client = _client(MockClient((_) async {
        calls++;
        return _json(
          429,
          {
            'success': false,
            'code': 'DAILY_LIMIT_EXCEEDED',
            'message': 'Daily limit reached',
            'retryAfter': 3600,
            'upgradeUrl': 'https://vedika.io/pricing',
          },
          // Per-minute headers say plenty of headroom; they must not matter.
          headers: {'x-ratelimit-remaining': '59', 'retry-after': '1'},
        );
      }));
      await expectLater(
        client.get('/v2/anything'),
        throwsA(isA<VedikaRateLimitError>()
            .having((e) => e.isDailyLimit, 'isDailyLimit', isTrue)
            .having((e) => e.isRetryable, 'isRetryable', isFalse)
            .having((e) => e.upgradeUrl, 'upgradeUrl',
                'https://vedika.io/pricing')),
      );
      expect(calls, 1);
      client.dispose();
    });

    test('MONTHLY_SPEND_LIMIT_REACHED is not retryable and is not a daily limit',
        () async {
      var calls = 0;
      final client = _client(MockClient((_) async {
        calls++;
        return _json(
          429,
          {
            'success': false,
            'code': 'MONTHLY_SPEND_LIMIT_REACHED',
            'message': 'Monthly spend limit reached',
            'retryAfter': 1,
          },
          headers: {'x-ratelimit-remaining': '59', 'retry-after': '1'},
        );
      }));
      await expectLater(
        client.get('/v2/anything'),
        throwsA(isA<VedikaRateLimitError>()
            .having((e) => e.code, 'code', 'MONTHLY_SPEND_LIMIT_REACHED')
            .having((e) => e.isMonthlySpendLimit, 'isMonthlySpendLimit', isTrue)
            .having((e) => e.isDailyLimit, 'isDailyLimit', isFalse)
            .having((e) => e.isRetryable, 'isRetryable', isFalse)),
      );
      expect(calls, 1);
      client.dispose();
    });

    test('RATE_LIMIT_EXCEEDED carries retryAfter from the body', () async {
      final client = _client(MockClient((_) async => _json(
            429,
            {'code': 'RATE_LIMIT_EXCEEDED', 'retryAfter': 7},
            headers: {'retry-after': '99'},
          )));
      await expectLater(
        client.get('/v2/anything'),
        throwsA(isA<VedikaRateLimitError>()
            .having((e) => e.isRetryable, 'isRetryable', isTrue)
            .having((e) => e.retryAfterSeconds, 'retryAfterSeconds', 7)),
      );
      client.dispose();
    });

    test('falls back to the Retry-After header when the body has none',
        () async {
      final client = _client(MockClient((_) async => _json(
            429,
            {'code': 'RATE_LIMITED'},
            headers: {'retry-after': '12'},
          )));
      await expectLater(
        client.get('/v2/anything'),
        throwsA(isA<VedikaRateLimitError>()
            .having((e) => e.retryAfterSeconds, 'retryAfterSeconds', 12)),
      );
      client.dispose();
    });
  });

  test('401 is surfaced once and never retried', () async {
    var calls = 0;
    final client = _client(MockClient((_) async {
      calls++;
      return _json(401, {'error': 'Invalid API key'},
          headers: {'www-authenticate': 'Bearer error="invalid_token"'});
    }));
    await expectLater(
        client.get('/v2/anything'), throwsA(isA<VedikaAuthError>()));
    expect(calls, 1);
    client.dispose();
  });

  group('2xx other than 200 is success', () {
    for (final status in [201, 202, 204]) {
      test('$status returns the body', () async {
        final client = _client(MockClient((_) async => status == 204
            ? http.Response('', 204)
            : _json(status, {'success': true, 'data': {'jobId': 'j1'}})));
        final out = await client.post('/v2/astrology/vastu/jobs', {'a': 1},
            idempotencyKey: 'k-1');
        if (status == 204) {
          expect(out, isEmpty);
        } else {
          expect(out['success'], isTrue);
        }
        client.dispose();
      });
    }

    test('getRaw accepts a non-200 2xx', () async {
      final client =
          _client(MockClient((_) async => http.Response('<p>ok</p>', 202)));
      expect(await client.getRaw('/v2/widget/panchang'), '<p>ok</p>');
      client.dispose();
    });
  });

  test('a 422 is an API error and the call is not resent', () async {
    var calls = 0;
    final client = _client(MockClient((_) async {
      calls++;
      return _json(422, {'code': 'IDEMPOTENCY_KEY_REUSED', 'error': 'reused'});
    }));
    await expectLater(
      client.post('/v2/x', {}),
      throwsA(isA<VedikaApiError>()
          .having((e) => e.code, 'code', 'IDEMPOTENCY_KEY_REUSED')),
    );
    expect(calls, 1);
    client.dispose();
  });

  group('idempotency headers', () {
    test('every call carries its own key, and a Vastu scan none', () async {
      final seen = <http.BaseRequest>[];
      final client = _client(MockClient((r) async {
        seen.add(r);
        return _json(200, {'success': true});
      }));
      await client.get('/v2/astrology/panchang');
      await client.get('/v2/astrology/panchang');
      await client.post('/v2/astrology/birth-chart', {'latitude': 1});
      await client.post(
          '/v2/reports/prebuilt/generate', {'idempotencyKey': 'report-1'});
      await client.post('/v2/astrology/vastu/scans/save', {});
      final keys = [for (final r in seen) r.headers['Idempotency-Key']];
      expect(keys.take(3), everyElement(isNotEmpty));
      expect(keys.take(3).toSet().length, 3);
      expect(keys.skip(3), ['report-1', null]);
      for (final r in seen) {
        final names = r.headers.keys.map((k) => k.toLowerCase()).toSet();
        expect(names.contains('x-idempotency-key'), isFalse,
            reason: r.url.path);
        expect(names.contains('x-request-id'), isFalse, reason: r.url.path);
      }
      client.dispose();
    });

    test('an explicit key rides as Idempotency-Key', () async {
      late http.BaseRequest seen;
      final client = _client(MockClient((r) async {
        seen = r;
        return _json(200, {'success': true});
      }));
      await client.post('/v2/astrology/vastu/jobs', {}, idempotencyKey: 'job-1');
      expect(seen.headers['Idempotency-Key'], 'job-1');
      client.dispose();
    });
  });

  test('X-SDK carries the version in pubspec.yaml', () async {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final version =
        RegExp(r'^version:\s*(\S+)', multiLine: true).firstMatch(pubspec)!.group(1);
    late http.BaseRequest seen;
    final client = _client(MockClient((r) async {
      seen = r;
      return _json(200, {'success': true});
    }));
    await client.get('/v2/astrology/horoscope-signs');
    expect(seen.headers['X-SDK'], 'vedika-flutter/$version');
    expect(VedikaClient.sdkVersion, version);
    expect(seen.headers['Authorization'], 'Bearer vk_test_x');
    client.dispose();
  });

  group('OpenAPI error shapes and spiritual.pilgrimage payload', () {
    test('extracts nested Error code and message without stringifying Map',
        () async {
      final client = _client(MockClient((_) async => _json(400, {
            'success': false,
            'error': {
              'code': 'MISSING_DATETIME',
              'message': 'datetime is required',
            },
          })));
      await expectLater(
        client.post('/v2/astrology/birth-chart', {}),
        throwsA(isA<VedikaApiError>()
            .having((e) => e.statusCode, 'statusCode', 400)
            .having((e) => e.code, 'code', 'MISSING_DATETIME')
            .having((e) => e.message, 'message', 'datetime is required')),
      );
      client.dispose();
    });

    test('parses HTTP 529 ModelError type and message as VedikaServerError',
        () async {
      final client = _client(MockClient((_) async => _json(529, {
            'type': 'error',
            'error': {
              'type': 'overloaded_error',
              'message': 'The model is busy',
            },
            'request_id': 'req_529',
          })));
      await expectLater(
        client.post('/v1/messages', {}),
        throwsA(isA<VedikaServerError>()
            .having((e) => e.statusCode, 'statusCode', 529)
            .having((e) => e.code, 'code', 'overloaded_error')
            .having((e) => e.message, 'message', 'The model is busy')),
      );
      client.dispose();
    });

    test('429 reads nested error code/message and retryAfterSeconds', () async {
      final client = _client(MockClient((_) async => _json(429, {
            'success': false,
            'error': {
              'code': 'DAILY_LIMIT_EXCEEDED',
              'message': 'Daily cap reached',
            },
            'retryAfterSeconds': 45,
          })));
      await expectLater(
        client.get('/v2/anything'),
        throwsA(isA<VedikaRateLimitError>()
            .having((e) => e.code, 'code', 'DAILY_LIMIT_EXCEEDED')
            .having((e) => e.message, 'message', 'Daily cap reached')
            .having((e) => e.isDailyLimit, 'isDailyLimit', isTrue)
            .having((e) => e.isRetryable, 'isRetryable', isFalse)
            .having((e) => e.retryAfterSeconds, 'retryAfterSeconds', 45)),
      );
      client.dispose();
    });

    test('spiritual.pilgrimage sends birth details to /v2/spiritual/pilgrimage',
        () async {
      late Map<String, dynamic> sentBody;
      late String sentPath;
      final client = _client(MockClient((r) async {
        sentPath = r.url.path;
        sentBody = jsonDecode(r.body) as Map<String, dynamic>;
        return _json(200, {'success': true, 'data': {}});
      }));
      await client.spiritual.pilgrimage({
        'datetime': '1990-06-15T14:30:00+05:30',
        'latitude': 28.6139,
        'longitude': 77.2090,
        'timezone': '+05:30',
      });
      expect(sentPath, '/v2/spiritual/pilgrimage');
      expect(sentBody['datetime'], '1990-06-15T14:30:00+05:30');
      expect(sentBody['latitude'], 28.6139);
      expect(sentBody['longitude'], 77.2090);
      expect(sentBody['timezone'], '+05:30');
      client.dispose();
    });
  });
}
