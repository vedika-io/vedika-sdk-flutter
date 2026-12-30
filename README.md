# Vedika SDK for Flutter/Dart

Official Flutter/Dart SDK for the [Vedika Intelligence API](https://vedika.io) -- the world's most comprehensive astrology and spiritual intelligence API.

Covers **23 domains** including Vedic astrology, Western astrology, tarot, Chinese astrology, I Ching, numerology, crystals, runes, human design, palmistry, and more.

## Installation

Install the published [vedika_sdk package](https://pub.dev/packages/vedika_sdk)
from pub.dev. Add to your `pubspec.yaml`:

```yaml
dependencies:
  vedika_sdk: ^1.3.0
```

To use the same release from GitHub instead, pin the release tag:

```yaml
dependencies:
  vedika_sdk:
    git:
      url: https://github.com/vedika-io/vedika-sdk-flutter.git
      ref: v1.3.0
```

Then run:

```bash
dart pub get
```

## Ask a question

```dart
const birth = BirthDetails(
    datetime: '1990-06-15T14:30:00+05:30',
    latitude: 28.6139,
    longitude: 77.2090,
    timezone: '+05:30');

final answer = await vedika.query
    .stream('Career kaisa rahega?', birthDetails: birth)
    .finalAnswer(onEvent: (event) => setState(() => shown += event.text ?? ''));

final ask = answer.askUser;
if (ask != null) {
  final pick = ask.questions.first.options.first.label;
  await vedika.query
      .replyToAskUser([pick],
          conversationId: answer.conversationId!, birthDetails: birth)
      .finalAnswer();
}
```

## Files, charts and your own tools

`VedikaAnswer.fromJson` reads the reply of
`ask`, with the same fields a streamed answer has.

```dart
final answer = VedikaAnswer.fromJson(await vedika.query.ask(
  'What did this reading say about my career, and does my chart agree?',
  birthDetails: birth,
  attachments: [
    VedikaFile(
        title: 'reading-2024.pdf',
        mediaType: 'application/pdf',
        data: await File('reading-2024.pdf').readAsBytes()),
  ],
  show: ['chart', 'card'], // what your app can show
));
for (final chart in answer.charts) {
  showPicture(chart.dataUrl, chart.alt); // an SVG data URL
}
```

`answer.cards`, `answer.webSearch` (with `webSearch: true`) and
`answer.limitedReason` sit beside the words too.

A stream also sends your tool's input as it is written, in
`tool_use_delta` events; run calls only from `tool_use`.

A PDF can also go by link: `VedikaFile.link('https://...', title: 'reading.pdf')`.

`ask` and `stream` also take `maxTokens`, `effort`, `model`, `thinking`, `detail`, `stop` and
`idempotencyKey`, your own key that makes a repeat of the same request safe.
`toolChoice` says which tool may or must be called, such as `{'type': 'auto'}`.
A tool's `extra` holds its other keys, such as `strict`. A tool type of the model
API that your app runs needs no schema:
`VedikaTool.typed(type: 'bash_20250124', name: 'bash')`. The model API's `computer_toolset_20260801` and `browser_toolset_20260801` take no name (`VedikaTool.typed(type: 'computer_toolset_20260801')`), their calls carry `toolsetName`, and a tool type can start `bash_`, `text_editor_`, `computer_`, `browser_`, `memory_` or `wait_`.

Name your own tools in `tools`. When the answer needs one, the turn stops and
the calls come back in `answer.toolCalls`. Run them, then send the same question
again with the results. The first request's tools stay in force.

```dart
final next = await vedika.query.ask(question,
    birthDetails: birth,
    toolTurnId: answer.toolCalls!.turnId,
    toolResults: [
      VedikaToolResult(
          toolUseId: answer.toolCalls!.calls.first.id, content: dates),
    ]);
```

Files are a PDF or plain text. A PDF holds at most 600 pages and has no password, and everything you send must fit in 1,000,000 tokens. We add no other limit beyond the 25 MB request body. A Pro
Ultra question takes up to 600 photos, 10 MB each as base64; photos and files sent as data share the 25 MB body. Tool names are 1 to 128 letters, digits, `_` or `-`,
and a tool's input schema can be any schema the model API takes. A tool call's input is what the model wrote: check
it before you use it. Every new request gets a new answer; only a repeat of the same
request with the same `Idempotency-Key` within 6 hours returns the same answer, free. The max tokens setting goes up
to 128,000 there and covers thinking and the written answer together, so leave room for both. Both are
billed as output.

The model writes finished files with code: a CSV, or a Word, Excel, PowerPoint or PDF file when `container`
names that skill (`docx`, `xlsx`, `pptx` or `pdf`). Each skill needs only its `skill_id`. `container` goes with a
question as you write it. The files come in `answer.files`, each with its `id`, `title`, `mimeType` and
`sizeBytes`; on a stream each one is a `file` event, and `finalAnswer()` collects them. `downloadFile` returns
the bytes. A file is stored until you delete it with `DELETE /v1/files/{id}`.

```dart
final reply = await vedika.query.ask('Make my chart a PDF',
    birthDetails: birth,
    container: {
      'skills': [
        {'skill_id': 'pdf'}
      ]
    });
for (final file in VedikaAnswer.fromJson(reply).files) {
  final bytes = await vedika.query.downloadFile(file.id);
  await File(file.title.split('/').last).writeAsBytes(bytes);
}
```

## Memory for each of your users

Send your own id for the end user as `memoryUserId`. With memory across chats on
for the key (dashboard, AI defaults), the next chat can use what was saved for
that id.

```dart
final saved = await vedika.query.getMemory('user_42'); // saved['text']
await vedika.query.replaceMemory('user_42', 'Prefers short answers in Hindi.');
await vedika.query.deleteMemory('user_42');
await vedika.query.deleteConversation(answer.conversationId!);
```

## Room scan

`RoomScanController` reads the messages a room-scan page posts, keeps the scan state and uploads the finished capture to `POST /v2/astrology/vastu/ar/room-capture`. The package has no WebView dependency; use the WebView package your app already has:

```dart
final scan = RoomScanController(client: vedika);
final web = WebViewController()
  ..setJavaScriptMode(JavaScriptMode.unrestricted)
  ..addJavaScriptChannel('VedikaHost',
      onMessageReceived: (m) => scan.handleMessage(m.message))
  ..loadRequest(Uri.parse(scanPageUrl));
scan.inject = web.runJavaScript;
// scan.snapshot.phase: idle, scanning, captured, uploading, uploaded,
// cancelled, unsupported or failed. Then: await scan.upload();
```

A scan the user closes before a capture exists is `cancelled`, a platform that cannot scan is `unsupported` (call `markUnsupported()`), and every `upload()` retry of one capture reuses one idempotency key. A native scanner can hand in its own capture with `acceptCapture`.

## Your API key stays on your server

Anything compiled into a shipped app can be extracted by anyone who installs it,
so a `vk_live_` or `vk_ent_` key must never be in a Flutter app. Point the client
at your own backend, which holds the key:

```dart
final vedika = VedikaClient(
  apiKey: userSessionToken, // your app's own token for this user, not a Vedika key
  baseUrl: 'https://your-api.example',
  trustedHosts: const ['your-api.example'],
);
```

The client sends `Authorization: Bearer <apiKey>` to your backend with the same
`/v2/...` paths the Vedika API uses. Your backend then:

- checks the session token;
- forwards only the operations your app uses, with a capped body size and a
  per-user rate limit (every forwarded production call is billed to your key);
- replaces the `Authorization` header with your Vedika key, forwards the
  `Idempotency-Key` header, and sends the call to `https://api.vedika.io`.

Server-side Dart can talk to the API directly, reading the key from its
environment: `VedikaClient(apiKey: Platform.environment['VEDIKA_API_KEY']!)`.

## Quick Start

```dart
import 'package:vedika_sdk/vedika_sdk.dart';

void main() async {
  // `vedika` is the client from the section above.

  try {
    // Get a birth chart
    final chart = await vedika.astrology.birthChart(BirthDetails(
      datetime: '1990-06-15T10:30:00',
      latitude: 18.5204,
      longitude: 73.8567,
      timezone: 'Asia/Kolkata',
    ));
    print('Birth chart: ${chart['data']}');

    // Draw a tarot card
    final tarot = await vedika.tarot.drawSingle(
      question: 'What energy surrounds me today?',
    );
    print('Tarot: ${tarot['data']}');

    // Daily horoscope
    final horoscope = await vedika.daily.horoscope('aries');
    print('Horoscope: ${horoscope['data']}');

  } on VedikaAuthError {
    print('Invalid API key');
  } on VedikaInsufficientCredits {
    print('Please add funds to your wallet');
  } finally {
    vedika.dispose();
  }
}
```

## Available Services

| Service | Domain | Endpoints | Description |
|---------|--------|-----------|-------------|
| `vedika.astrology` | Vedic Astrology | 70+ | Birth charts, dashas, doshas, panchang, muhurta, KP, Jaimini, Tajaka, Vastu, Lal Kitab, numerology, festivals |
| `vedika.western` | Western Astrology | 50+ | Natal, transits, progressions, solar returns, synastry, composites, midpoints, harmonics, astrocartography |
| `vedika.tarot` | Tarot | 25 | Card database, 15 spread types, AI interpretation, compatibility, astro-fusion |
| `vedika.chinese` | Chinese Astrology | 15 | Zodiac, Ba Zi, Feng Shui, Zi Wei, compatibility, daily/monthly/yearly |
| `vedika.iching` | I Ching | 8 | Hexagram casting, lookup, changing lines, question, interpretation, compatibility |
| `vedika.numerology` | Numerology | 18+ | Pythagorean, Chaldean, Lo Shu, Vedic, Kabbalah, business/phone/address |
| `vedika.matrimony` | Matrimony | 15 | Compatibility, dosha cancellation, North/South match, bulk match, D9, PDF report |
| `vedika.humanDesign` | Human Design | 10 | BodyGraph, type, strategy, authority, profile, centers, gates, channels |
| `vedika.crystals` | Crystals | 10 | Zodiac/planet/chakra lookup, healing, compatibility, birth crystal, meditation |
| `vedika.spiritual` | Spiritual | 10 | Mantra, deity, meditation, pilgrimage, puja, rudraksha, yantra, karma, fasting |
| `vedika.health` | Health | 8 | Vulnerabilities, Ayurvedic type, mental wellness, chakra, yoga, diet |
| `vedika.career` | Career & Finance | 7 | Suitable careers, timing, promotion, wealth, investment, business, property |
| `vedika.daily` | Daily Content | 12 | Horoscope, tarot, angel number, crystal, mantra, panchang, moon phase, rune, I Ching, bundle, feed |
| `vedika.dreams` | Dreams | 6 | Symbol lookup, catalog, themes, interpret, lucky numbers, frequency |
| `vedika.angelNumbers` | Angel Numbers | 5 | Lookup, daily, personal, repeating, message |
| `vedika.biorhythm` | Biorhythm | 6 | Chart, today, critical days, compatibility, forecast, best days |
| `vedika.lifestyle` | Lifestyle | 8 | Love compatibility, zodiac gifts/food/travel/fitness, fortune cookie, spirit animal |
| `vedika.lenormand` | Lenormand | 5 | Single/three/grand tableau draw, card lookup, combination |
| `vedika.oracle` | Oracle Cards | 4 | Single/three draw, daily, themes |
| `vedika.palmistry` | Palmistry | 5 | Lines, mounts, fingers, shapes, AI reading |
| `vedika.runes` | Runes | 5 | Single/three/five draw, meaning, catalog |
| `vedika.calculators` | Calculators | 5 | FLAMES, love score, moon sign, sun sign, nakshatra finder |
| `vedika.reports` | Reports | 7 | Nakshatra predictions, house/rashi/planet reports, complete life report |
| `vedika.widgets` | Widgets | 5 | Embeddable HTML widgets (horoscope, tarot, compatibility, panchang, birth chart) |
| `vedika.geocode` | Geocode | 3 | Search, resolve, reverse (free utility) |

## Error Handling

The SDK throws typed exceptions:

```dart
try {
  final result = await vedika.tarot.drawSingle();
} on VedikaAuthError catch (e) {
  // 401 - Invalid or missing API key
  print(e.message);
} on VedikaInsufficientCredits catch (e) {
  // 402 - Wallet balance too low. Never retried: nothing was charged.
  print('need \$${e.required}, have \$${e.available}, short \$${e.deficit}');
  print('add funds: ${e.purchaseUrl}');
} on VedikaSubscriptionError catch (e) {
  // 403 - Subscription inactive
  print(e.message);
} on VedikaRateLimitError catch (e) {
  // 429 - read e.code, not rate-limit headers.
  if (e.isDailyLimit) {
    // DAILY_LIMIT_EXCEEDED: retrying will keep failing; upgrade or wait for
    // the daily reset.
    print('Daily limit reached. Upgrade: ${e.upgradeUrl}');
  } else if (e.isMonthlySpendLimit) {
    // MONTHLY_SPEND_LIMIT_REACHED: the account's monthly spend limit is
    // reached. It clears only in the new month, or when the owner raises or
    // removes the limit under Billing. Retrying will keep failing.
    print('Monthly spend limit reached.');
  } else {
    // RATE_LIMIT_EXCEEDED: waiting retryAfterSeconds is enough.
    print('Retry after ${e.retryAfterSeconds} seconds');
  }
} on VedikaServerError catch (e) {
  // 5xx - Server error
  print(e.message);
} on VedikaApiError catch (e) {
  // Any other API error
  print(e.message);
}
```

The client never retries a request by itself. Every call carries an
`Idempotency-Key` (Vastu scan operations excepted: their identity is in the
body). When you retry a paid call yourself, pass the same `idempotencyKey:` both
times so it is charged once.

## Configuration

```dart
// Server-side Dart. In a mobile or web app, use your own backend (see above).
final vedika = VedikaClient(
  apiKey: Platform.environment['VEDIKA_API_KEY']!,
  baseUrl: 'https://api.vedika.io',  // default
  timeout: Duration(seconds: 60),     // default: 30s
);
```

### Where your API key is allowed to go

The client attaches `Authorization: Bearer <your key>` only to an approved
origin. `baseUrl` is validated when the client is constructed, and a
disallowed value throws `ArgumentError` before any request is made:

| baseUrl | Result |
| --- | --- |
| `https://api.vedika.io` (default) | allowed |
| `http://localhost:8080`, `http://127.0.0.1:8080` | allowed (local development) |
| `https://anything-else.example` | **refused** |
| `http://api.vedika.io` | refused (cleartext); opt in with `allowInsecureHttp: true` |
| `https://api.vedika.io@attacker.example` | refused (embedded credentials) |

Redirects are never followed, so a `3xx` response cannot move your key to
another origin; it surfaces as a `VedikaApiError` instead.

If you deliberately route through your own gateway, name that exact host:

```dart
final vedika = VedikaClient(
  apiKey: userSessionToken,
  baseUrl: 'https://vedika-proxy.your-company.internal',
  trustedHosts: const ['vedika-proxy.your-company.internal'],
);
```

There is no "allow any host" switch. `allowInsecureHttp` relaxes the scheme
only; it never widens the host gate.

> **Mobile note.** Treat any key embedded in a Flutter app as public. Keep the
> Vedika key on your server, and never read `baseUrl` from remote config, a deep
> link, or a QR code.

## Testing

Inject a mock HTTP client for testing:

```dart
import 'package:http/testing.dart';

final mockClient = MockClient((request) async {
  return http.Response('{"success": true, "data": {}}', 200);
});

final vedika = VedikaClient(
  apiKey: 'vk_test_key',
  httpClient: mockClient,
);
```

## Response Format

All endpoints return `Map<String, dynamic>` with this structure:

```json
{
  "success": true,
  "data": { ... },
  "billing": {
    "charged": 0.00005,
    "currency": "USD"
  },
  "meta": {
    "engine": "vedika-intelligence",
    "version": "2.1.0"
  }
}
```

Use the typed model classes for parsing:

```dart
final response = await vedika.astrology.birthChart(birthDetails);
final planets = (response['data']['planets'] as List)
    .map((p) => PlanetPosition.fromJson(p))
    .toList();
```

## Multi-language Support

Most endpoints support `?lang=` parameter, which takes any of 30 language codes (English plus 29 others). A string without a cached translation stays in English; check each endpoint's documentation for coverage:

```dart
final panchang = await vedika.astrology.panchang({
  'datetime': '2026-01-01T06:00:00',
  'latitude': 18.52,
  'longitude': 73.85,
  'lang': 'hi', // Hindi
});
```

## CAD and BIM plans

The typed `vedika.cad` service imports DXF or IFC and exports editable R2013 DXF.
These operations are paid. Set an exact USD budget string and retain the same
idempotency key when retrying an unchanged request.

```dart
final imported = await vedika.cad.importDxf(
  VastuPlanImportDxfRequest(
    dxf: drawingText,
    fileName: 'floor.dxf',
    layerRoles: {'A-SPACE': VastuCadLayerRole.room},
    maxChargeUsd: '0.10',
  ),
  idempotencyKey: 'floor-v1-import',
);
final exported = await vedika.cad.exportDxf(
  VastuPlanExportDxfRequest(
    plan: imported.data!.plan.toJson(),
    zones: 16,
    maxChargeUsd: '0.10',
  ),
  idempotencyKey: 'floor-v1-export',
);
final drawing = exported.data!.dxf;
```

Use `vedika.cad.importIfc(VastuPlanImportIfcRequest(ifc: stepText, maxChargeUsd:
'0.10'), idempotencyKey: 'building-v1-import')` for named spaces per storey.
DXF imports retain source units/handles; IFC imports retain GlobalIds and north.
Inspect `needsReview` and `mappingReport` before using an imported plan. DWG
returns HTTP 415 with guidance to convert to DXF; the SDK preserves that error.

## Links

- [API Documentation](https://vedika.io/docs)
- [Dashboard](https://vedika.io/dashboard)
- [JavaScript SDK](https://www.npmjs.com/package/@vedika-io/sdk)
- [Python SDK](https://pypi.org/project/vedika-sdk/)

## License

MIT License. See [LICENSE](LICENSE).
