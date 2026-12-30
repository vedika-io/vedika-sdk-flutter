import 'dart:async';
import 'dart:convert';
import 'dart:math' show Random;
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'config.dart';
import 'exceptions.dart';
import 'models/answer.dart';
import 'services/query_service.dart';
import 'services/astrology_service.dart';
import 'services/vastu_cad_service.dart';
import 'services/vastu_rules_service.dart';
import 'services/vastu_collaboration_service.dart';
import 'services/western_service.dart';
import 'services/tarot_service.dart';
import 'services/chinese_service.dart';
import 'services/iching_service.dart';
import 'services/numerology_service.dart';
import 'services/matrimony_service.dart';
import 'services/human_design_service.dart';
import 'services/crystal_service.dart';
import 'services/spiritual_service.dart';
import 'services/health_service.dart';
import 'services/career_service.dart';
import 'services/daily_service.dart';
import 'services/dream_service.dart';
import 'services/angel_number_service.dart';
import 'services/biorhythm_service.dart';
import 'services/lifestyle_service.dart';
import 'services/lenormand_service.dart';
import 'services/oracle_service.dart';
import 'services/palmistry_service.dart';
import 'services/rune_service.dart';
import 'services/calculator_service.dart';
import 'services/report_service.dart';
import 'services/widget_service.dart';
import 'services/geocode_service.dart';

/// Main client for the Vedika Intelligence API.
///
/// Access all 23 domain services. A Vedika API key belongs on a server; an app
/// points the client at your own backend, which adds the key:
///
/// ```dart
/// final vedika = VedikaClient(
///   apiKey: userSessionToken, // your app's own token, not a Vedika key
///   baseUrl: 'https://your-api.example',
///   trustedHosts: const ['your-api.example'],
/// );
/// final chart = await vedika.astrology.birthChart(birthDetails);
/// vedika.dispose();
/// ```
class VedikaClient {
  /// SDK configuration (API key, base URL, timeout).
  final VedikaConfig config;

  final http.Client _httpClient;
  final bool _ownsClient;

  /// The single host this client is permitted to send the API key to, pinned at
  /// construction from the validated [config.baseUrl].
  late final String _allowedHost;

  /// The canonical Vedika API origin. The only host allowed by default.
  static const String vedikaApiHost = 'api.vedika.io';

  /// SDK version sent as `X-SDK`. Keep in step with `pubspec.yaml`.
  static const String sdkVersion = '1.3.0';

  /// Plain-language questions, whole or streamed, with `ask_user` replies.
  late final QueryService query;

  /// Vedic astrology: birth charts, dashas, doshas, panchang, muhurta,
  /// matching, predictions, KP, Jaimini, Tajaka, Vastu, Lal Kitab,
  /// numerology, ashtakavarga, divisional charts, and more.
  late final AstrologyService astrology;

  /// Typed DXF/IFC intake and editable CAD export.
  late final VastuCadService cad;
  late final VastuRulesService rules;

  /// Property sharing, assessment review, activity and erasure.
  late final VastuCollaborationService properties;

  /// Western (tropical) astrology: natal charts, transits, progressions,
  /// solar returns, synastry, composites, midpoints, harmonics.
  late final WesternService western;

  /// Tarot: 25 endpoints for card lookups, spreads, readings, AI
  /// interpretation, compatibility, and astro-fusion.
  late final TarotService tarot;

  /// Chinese astrology: zodiac, Ba Zi, Feng Shui, Zi Wei, compatibility,
  /// daily/monthly/yearly forecasts, calendar.
  late final ChineseService chinese;

  /// I Ching: hexagram casting, lookup, changing lines, daily readings,
  /// question-based casting, trigrams, interpretation.
  late final IChingService iching;

  /// Numerology (standalone): life path, destiny, personality, soul urge,
  /// complete profile, and compatibility.
  late final NumerologyService numerology;

  /// Matrimony: compatibility scoring, dosha cancellation, North/South
  /// matching, Mangal quick-check, Nadi, bulk match, D9 analysis.
  late final MatrimonyService matrimony;

  /// Human Design: BodyGraph chart, type, strategy, authority, profile,
  /// centers, gates, channels, compatibility, transit.
  late final HumanDesignService humanDesign;

  /// Crystals and gemstones: zodiac/planet/chakra lookup, properties,
  /// catalog, healing, compatibility, birth crystal, meditation.
  late final CrystalService crystals;

  /// Spiritual: mantra, deity, meditation, pilgrimage, puja, rudraksha,
  /// yantra, past-life, karma, fasting.
  late final SpiritualService spiritual;

  /// Health astrology: vulnerabilities, timing, remedies, Ayurvedic type,
  /// mental wellness, chakra, yoga, diet.
  late final HealthService health;

  /// Career and finance: suitable careers, timing, promotion, wealth,
  /// investment, business start, property.
  late final CareerService career;

  /// Daily content: horoscope, tarot, angel number, crystal, mantra,
  /// panchang, muhurta, moon phase, rune, I Ching, bundle, feed.
  late final DailyService daily;

  /// Dream interpretation: symbol lookup, catalog, themes, interpret,
  /// lucky numbers, frequency analysis.
  late final DreamService dreams;

  /// Angel numbers: lookup, daily, personal, repeating, message.
  late final AngelNumberService angelNumbers;

  /// Biorhythm: chart, today, critical days, compatibility, forecast,
  /// best days.
  late final BiorhythmService biorhythm;

  /// Lifestyle: love compatibility, zodiac gifts/food/travel/fitness,
  /// fortune cookie, spirit animal, lucky color.
  late final LifestyleService lifestyle;

  /// Lenormand: single/three-card/grand tableau draws, card lookup,
  /// combination interpretation.
  late final LenormandService lenormand;

  /// Oracle cards: single/three-card draw, daily, themes.
  late final OracleService oracle;

  /// Palmistry: lines, mounts, fingers, shapes, AI reading.
  late final PalmistryService palmistry;

  /// Runes (Elder Futhark): single/three/five draw, meaning lookup,
  /// catalog.
  late final RuneService runes;

  /// Fun calculators: FLAMES, love score, moon sign, sun sign,
  /// nakshatra finder.
  late final CalculatorService calculators;

  /// Reports: nakshatra predictions (daily/weekly/monthly),
  /// house/rashi/planet reports, complete life report.
  late final ReportService reports;

  /// Embeddable HTML widgets: horoscope, tarot, compatibility,
  /// panchang, birth chart.
  late final WidgetService widgets;

  /// Geocode utilities: search, resolve, reverse.
  late final GeocodeService geocode;

  /// Creates a [VedikaClient].
  ///
  /// [apiKey] is required. Format: `vk_live_*` (production)
  /// or `vk_ent_*` (enterprise).
  ///
  /// Optionally inject a custom [httpClient] for testing.
  ///
  /// [trustedHosts] is the deliberate, per-host escape hatch for a customer
  /// gateway or reverse proxy. You must name the exact host the API key is
  /// allowed to reach; there is no blanket "any host" switch, because that is
  /// the bug this gate exists to prevent.
  VedikaClient({
    required String apiKey,
    String? baseUrl,
    Duration? timeout,
    http.Client? httpClient,
    bool allowInsecureHttp = false,
    List<String> trustedHosts = const [],
  })  : config = VedikaConfig(
          apiKey: apiKey,
          baseUrl: baseUrl ?? 'https://api.vedika.io',
          timeout: timeout ?? const Duration(seconds: 30),
        ),
        _httpClient = httpClient ?? http.Client(),
        _ownsClient = httpClient == null {
    // Credential-routing policy. Two independent gates, both closed by
    // default:
    //   scheme - the key rides only on HTTPS, so a cleartext baseUrl can't ship
    //            it in the clear. HTTP is allowed for loopback (local dev);
    //            remote HTTP only behind an explicit, clearly-unsafe opt-in.
    //   origin - the key is attached only for the Vedika API host, loopback, or
    //            a host the caller named in [trustedHosts]. Without this an
    //            attacker-supplied baseUrl (remote config, deep link, QR) makes
    //            a shipped mobile app POST the customer's key to the attacker.
    // Throws on anything else, before any request can carry the key.
    _assertSafeBaseUrl(config.baseUrl, allowInsecureHttp, trustedHosts);
    _allowedHost = Uri.parse(config.baseUrl).host.toLowerCase();
    query = QueryService(this);
    astrology = AstrologyService(this);
    cad = VastuCadService(this);
    rules = VastuRulesService(this);
    properties = VastuCollaborationService(this);
    western = WesternService(this);
    tarot = TarotService(this);
    chinese = ChineseService(this);
    iching = IChingService(this);
    numerology = NumerologyService(this);
    matrimony = MatrimonyService(this);
    humanDesign = HumanDesignService(this);
    crystals = CrystalService(this);
    spiritual = SpiritualService(this);
    health = HealthService(this);
    career = CareerService(this);
    daily = DailyService(this);
    dreams = DreamService(this);
    angelNumbers = AngelNumberService(this);
    biorhythm = BiorhythmService(this);
    lifestyle = LifestyleService(this);
    lenormand = LenormandService(this);
    oracle = OracleService(this);
    palmistry = PalmistryService(this);
    runes = RuneService(this);
    calculators = CalculatorService(this);
    reports = ReportService(this);
    widgets = WidgetService(this);
    geocode = GeocodeService(this);
  }

  /// Sends a request with redirect-following DISABLED.
  ///
  /// Credential-routing hardening: the `http` convenience methods
  /// (`get`/`post`) follow redirects with `followRedirects = true` and re-send
  /// the `Authorization` header to the redirect destination, leaking the API
  /// key to whatever origin a 3xx points at. Building the request explicitly
  /// with `followRedirects = false` means a 3xx is returned as-is and surfaces
  /// as an error in [_handleResponse] — the key is never forwarded.
  Future<http.Response> _send(
    String method,
    Uri uri, {
    String? body,
    String? idempotencyKey,
    Duration? timeout,
  }) async {
    final request = _request(method, uri,
        body: body, idempotencyKey: idempotencyKey);
    final longest = timeout != null && timeout > config.timeout
        ? timeout
        : config.timeout;
    return _whole(await _httpClient.send(request).timeout(longest), longest);
  }

  /// The whole reply. A body that goes silent for [longest] ends the call.
  static Future<http.Response> _whole(
          http.StreamedResponse reply, Duration longest) async =>
      http.Response.bytes(
          await http.ByteStream(reply.stream.timeout(longest)).toBytes(),
          reply.statusCode,
          request: reply.request,
          headers: reply.headers,
          isRedirect: reply.isRedirect,
          persistentConnection: reply.persistentConnection,
          reasonPhrase: reply.reasonPhrase);

  /// Vastu scan operations carry their identity in the body and refuse any
  /// retry header.
  static final _scanPath =
      RegExp(r'/vastu/scans/(save|retrieve|list|delete|timelapse)$');

  /// The `Idempotency-Key` of a call the caller gave none. A key already in the
  /// body is repeated, because the two must not differ.
  static String? _callKey(Uri uri, String? body) {
    if (_scanPath.hasMatch(uri.path)) return null;
    final sent = body == null ? null : jsonDecode(body);
    final own = sent is Map
        ? sent['idempotencyKey'] ?? sent['idempotency_key']
        : null;
    if (own is String && own.isNotEmpty) {
      return own.codeUnits.any((u) => u < 33 || u > 126) ? null : own;
    }
    final random = Random.secure();
    return List.generate(
        16, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  }

  /// Builds a request that carries the key, for this client's host only.
  http.Request _request(
    String method,
    Uri uri, {
    String? body,
    String? idempotencyKey,
  }) {
    // Defence in depth: never attach the key to a host other than the one
    // validated at construction. The URI is built from config.baseUrl plus a
    // fixed "/v2/..." path, so this cannot fire today - it is here so that any
    // future change to URI construction fails closed instead of leaking.
    if (uri.host.toLowerCase() != _allowedHost) {
      throw ArgumentError.value(
        uri.toString(),
        'uri',
        'refusing to send credentials to "${uri.host}"; this client is '
            'pinned to "$_allowedHost"',
      );
    }
    final request = http.Request(method, uri);
    request.headers.addAll(_headers);
    if (idempotencyKey == null) {
      final key = _callKey(uri, body);
      if (key != null) request.headers['Idempotency-Key'] = key;
    } else {
      if (idempotencyKey.isEmpty ||
          idempotencyKey.codeUnits.any((unit) => unit < 33 || unit > 126)) {
        throw ArgumentError.value(idempotencyKey, 'idempotencyKey',
            'use a nonempty printable ASCII request key without spaces');
      }
      request.headers['Idempotency-Key'] = idempotencyKey;
    }
    request.followRedirects = false;
    if (body != null) request.body = body;
    return request;
  }

  /// The address of [path] on this API. A value put into a path (a sign, a
  /// planet) must not lead to another route: `..` is resolved away when the
  /// address is parsed, and `?` or `#` rewrites it.
  Uri _uri(String path) {
    final dots = RegExp(r'(^|/)(\.|%2e){1,2}(/|$)', caseSensitive: false);
    if (path.contains(RegExp(r'[?#\\]')) || dots.hasMatch(path)) {
      throw ArgumentError.value(path, 'path', 'has a part that is not a name');
    }
    return Uri.parse('${config.baseUrl.replaceFirst(RegExp(r'/$'), '')}$path');
  }

  /// Sends a GET request to the Vedika API.
  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, String>? queryParams,
  }) async {
    final uri = _uri(path)
        .replace(queryParameters: queryParams);
    final response = await _send('GET', uri);
    return _handleResponse(response);
  }

  /// Sends a GET request and returns the reply's bytes, as a file is.
  Future<Uint8List> getBytes(String path) async {
    final response = await _send('GET', _uri(path));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      _handleResponse(response); // will throw
    }
    return response.bodyBytes;
  }

  /// Sends a GET request and returns the raw response body as a string.
  /// Used for widget endpoints that return HTML.
  Future<String> getRaw(
    String path, {
    Map<String, String>? queryParams,
  }) async {
    final uri = _uri(path)
        .replace(queryParameters: queryParams);
    final response = await _send('GET', uri);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      _handleResponse(response); // will throw
    }
    return _text(response);
  }

  /// The API sends UTF-8. An older `http` reads a reply that names no charset as
  /// Latin-1, which breaks every Hindi or Tamil letter.
  static String _text(http.Response response) =>
      utf8.decode(response.bodyBytes, allowMalformed: true);

  /// Sends a POST request to the Vedika API.
  Future<Map<String, dynamic>> post(
    String path,
    Map<String, dynamic> body, {
    String? idempotencyKey,
    Duration? timeout,
  }) async {
    final uri = _uri(path);
    final response = await _send('POST', uri,
        body: jsonEncode(body),
        idempotencyKey: idempotencyKey,
        timeout: timeout);
    return _handleResponse(response);
  }

  /// Sends a PUT request to the Vedika API.
  Future<Map<String, dynamic>> put(
      String path, Map<String, dynamic> body) async {
    final uri = _uri(path);
    final response = await _send('PUT', uri, body: jsonEncode(body));
    return _handleResponse(response);
  }

  /// Sends a DELETE request to the Vedika API.
  Future<Map<String, dynamic>> delete(String path) async {
    final uri = _uri(path);
    final response = await _send('DELETE', uri);
    return _handleResponse(response);
  }

  /// The longest silence allowed between two frames of an answer stream.
  static const Duration _streamIdle = Duration(seconds: 120);

  /// POSTs and reads the reply as server-sent events. The request starts when
  /// the stream is listened to, and cancelling the subscription closes it. A
  /// streamed question is never sent a second time.
  Stream<VedikaStreamEvent> postEvents(String path, Map<String, dynamic> body,
      {String? idempotencyKey}) {
    final idle = config.timeout > _streamIdle ? config.timeout : _streamIdle;
    late final StreamController<VedikaStreamEvent> out;
    StreamSubscription<String>? lines;
    var cancelled = false;
    var name = '';
    var data = <String>[];
    var answering = false;

    void fail(Object error) {
      if (out.isClosed) return;
      out.addError(error);
      out.close();
    }

    // The transport error can name the request, so it is not passed on.
    const dropped = VedikaStreamCutError(
        'The connection dropped before the stream finished.');

    void line(String text) {
      if (text.isEmpty) {
        if (data.isNotEmpty) {
          final event = VedikaStreamEvent.parse(
              name.isEmpty ? 'message' : name, data.join('\n'),
              answering: answering);
          answering = answering || event.type == 'clause';
          out.add(event);
        }
        name = '';
        data = <String>[];
        return;
      }
      final colon = text.indexOf(':');
      final field = colon < 0 ? text : text.substring(0, colon);
      var value = colon < 0 ? '' : text.substring(colon + 1);
      if (value.startsWith(' ')) value = value.substring(1);
      if (field == 'data') data.add(value);
      if (field == 'event') name = value;
    }

    Future<void> start() async {
      try {
        final request = _request('POST', _uri(path),
            body: jsonEncode(body), idempotencyKey: idempotencyKey);
        request.headers['Accept'] = 'text/event-stream';
        final response =
            await _httpClient.send(request).timeout(config.timeout);
        if (response.statusCode < 200 || response.statusCode >= 300) {
          _handleResponse(await _whole(response, config.timeout));
        }
        final subscription = response.stream
            .timeout(idle)
            .transform(utf8.decoder)
            .transform(const LineSplitter())
            .listen(line,
                onError: (Object _) => fail(dropped),
                onDone: () => out.close(),
                cancelOnError: true);
        if (cancelled) {
          await subscription.cancel();
        } else {
          lines = subscription;
          if (out.isPaused) subscription.pause();
        }
      } on VedikaApiError catch (error) {
        fail(error);
      } on ArgumentError catch (error) {
        fail(error);
      } catch (_) {
        fail(dropped);
      }
    }

    out = StreamController<VedikaStreamEvent>(
      onListen: start,
      onPause: () => lines?.pause(),
      onResume: () => lines?.resume(),
      onCancel: () {
        cancelled = true;
        return lines?.cancel();
      },
    );
    return out.stream;
  }

  Map<String, String> get _headers => {
        'Authorization': 'Bearer ${config.apiKey}',
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        'X-SDK': 'vedika-flutter/$sdkVersion',
      };

  static String _errorMessage(Map<String, dynamic> body, String fallback) {
    final msg = body['message'];
    if (msg is String && msg.trim().isNotEmpty) return msg;
    final err = body['error'];
    if (err is String && err.trim().isNotEmpty) return err;
    if (err is Map) {
      final nested = err['message'];
      if (nested is String && nested.trim().isNotEmpty) return nested;
    }
    return fallback;
  }

  static int? _parseRetrySeconds(Object? value) {
    if (value is num && value.isFinite && value >= 0) return value.toInt();
    if (value is String) {
      final trimmed = value.trim();
      final i = int.tryParse(trimmed);
      if (i != null && i >= 0) return i;
      final d = double.tryParse(trimmed);
      if (d != null && d.isFinite && d >= 0) return d.toInt();
    }
    return null;
  }

  static int? _retryAfterSeconds(
      Map<String, dynamic> body, Map<String, String> headers) {
    final err = body['error'];
    final nestedRetry = err is Map ? err['retryAfter'] : null;
    for (final candidate in [
      body['retryAfter'],
      nestedRetry,
      body['retryAfterSeconds'],
      headers['retry-after'],
    ]) {
      final parsed = _parseRetrySeconds(candidate);
      if (parsed != null) return parsed;
    }
    return null;
  }

  Map<String, dynamic> _handleResponse(http.Response response) {
    Map<String, dynamic> body;
    final text = _text(response);
    try {
      body = jsonDecode(text) as Map<String, dynamic>;
    } catch (_) {
      // An empty body (204, or an empty error page) has no message to carry.
      body = text.isEmpty ? <String, dynamic>{} : {'error': text};
    }

    // Every 2xx is success: async operations and pending collaboration invites
    // answer 202, and some answer 201 or 204. Accepting only 200 and 202 would
    // turn a good response into an error.
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return body;
    }

    switch (response.statusCode) {
      case 401:
        throw VedikaAuthError(
          _errorMessage(body, 'Invalid API key'),
          body: body,
        );
      case 402:
        throw VedikaInsufficientCredits(
          _errorMessage(body, 'Insufficient wallet balance'),
          body: body,
        );
      case 403:
        throw VedikaSubscriptionError(
          _errorMessage(body, 'Subscription inactive'),
          body: body,
        );
      case 422:
        throw VedikaApiError(
          _errorMessage(body, 'API error: 422'),
          statusCode: 422,
          body: body,
        );
      case 429:
        // The body `code` names the limiter that refused the call. The
        // rate-limit headers describe the per-minute limiter only, so nothing
        // here is decided from them. `retryAfter` in the body wins over the
        // Retry-After header. This client never retries a 429 by itself.
        throw VedikaRateLimitError(
          _errorMessage(body, 'Rate limit exceeded'),
          body: body,
          retryAfterSeconds: _retryAfterSeconds(body, response.headers),
        );
      default:
        if (response.statusCode >= 300 && response.statusCode < 400) {
          // Credential routing: redirects are not followed, so the API
          // key is never forwarded to the redirect destination. A 3xx from the
          // API is unexpected and surfaced as an error rather than chased.
          throw VedikaApiError(
            'Unexpected redirect (HTTP ${response.statusCode}) not followed; '
            'credentials were not forwarded. Check baseUrl.',
            statusCode: response.statusCode,
            body: body,
          );
        }
        if (response.statusCode >= 500) {
          throw VedikaServerError(
            _errorMessage(body, 'Server error: ${response.statusCode}'),
            statusCode: response.statusCode,
            body: body,
          );
        }
        throw VedikaApiError(
          _errorMessage(body, 'API error: ${response.statusCode}'),
          statusCode: response.statusCode,
          body: body,
        );
    }
  }

  /// True only for genuine loopback: the literal `localhost` or a loopback IP
  /// (127.0.0.0/8, ::1). A DNS name that merely starts with "127." (e.g.
  /// `127.attacker.invalid`) is NOT loopback and must not bypass the policy.
  static bool _isLoopbackHost(String host) {
    final h = host.replaceAll(RegExp(r'^\[|\]$'), '').toLowerCase();
    if (h == 'localhost' || h == '::1') return true;
    // Parse-only 127.0.0.0/8 check. Deliberately NOT dart:io's
    // InternetAddress — that is unavailable on Flutter Web (compiled to JS it
    // throws UnsupportedOperation), which made http://127.0.0.1 dev unusable
    // there. Safe-direction: unusual loopback forms fall through and simply
    // require the allowInsecureHttp opt-in.
    final m = RegExp(r'^127\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$').firstMatch(h);
    if (m == null) return false;
    for (var i = 1; i <= 3; i++) {
      if ((int.tryParse(m.group(i)!) ?? 999) > 255) return false;
    }
    return true;
  }

  /// True when [host] is the Vedika API origin, loopback, or a host the caller
  /// explicitly named in `trustedHosts`. Exact, case-insensitive match only:
  /// suffix matching would accept `api.vedika.io.attacker.invalid`.
  static bool _isAllowedHost(String host, List<String> trustedHosts) {
    final h = host.toLowerCase();
    if (h == vedikaApiHost) return true;
    if (_isLoopbackHost(h)) return true;
    for (final t in trustedHosts) {
      final candidate = t.trim().toLowerCase();
      // A wildcard is not an allowlist. Reject it rather than honour it.
      if (candidate.isEmpty || candidate.contains('*')) continue;
      if (candidate == h) return true;
    }
    return false;
  }

  /// Enforce the credential-routing policy: scheme gate and origin
  /// gate. Throws [ArgumentError] on a disallowed baseUrl, so the key is never
  /// shipped in the clear or off-domain by misconfiguration.
  static void _assertSafeBaseUrl(
      String baseUrl, bool allowInsecureHttp, List<String> trustedHosts) {
    final uri = Uri.tryParse(baseUrl);
    if (uri == null || !uri.hasScheme) {
      throw ArgumentError.value(baseUrl, 'baseUrl', 'is not a valid URL');
    }
    // Reject embedded credentials / path / query / fragment: the URL
    // "https://api.vedika.io@attacker.invalid" parses with host
    // "attacker.invalid" but reads as api.vedika.io, so the Bearer key would
    // ride to the attacker on the first request.
    if (uri.userInfo.isNotEmpty) {
      throw ArgumentError.value(baseUrl, 'baseUrl',
          'must not contain embedded credentials (user:pass@host)');
    }
    if ((uri.path.isNotEmpty && uri.path != '/') ||
        uri.hasQuery ||
        uri.fragment.isNotEmpty) {
      throw ArgumentError.value(baseUrl, 'baseUrl',
          'must be a bare origin (scheme://host[:port]) with no path/query/fragment');
    }
    // Origin gate. Deliberately evaluated BEFORE the scheme decision so that
    // allowInsecureHttp relaxes the scheme only and can never widen the host.
    if (!_isAllowedHost(uri.host, trustedHosts)) {
      throw ArgumentError.value(
        baseUrl,
        'baseUrl',
        'host "${uri.host}" is not an approved Vedika origin - the API key '
            'would be sent off-domain. Use https://$vedikaApiHost, or name the '
            'host in trustedHosts if you deliberately route through a proxy',
      );
    }
    if (uri.scheme == 'https') return;
    if (uri.scheme == 'http') {
      if (_isLoopbackHost(uri.host) || allowInsecureHttp) return;
      throw ArgumentError.value(
        baseUrl,
        'baseUrl',
        'must be https:// — http:// is allowed only for loopback, or set '
            'allowInsecureHttp: true to opt in to remote cleartext HTTP',
      );
    }
    throw ArgumentError.value(
        baseUrl, 'baseUrl', 'must use the http or https scheme');
  }

  /// Closes the underlying HTTP client.
  ///
  /// Only closes the client if it was created by this instance
  /// (not injected via constructor).
  void dispose() {
    if (_ownsClient) {
      _httpClient.close();
    }
  }
}
