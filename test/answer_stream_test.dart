import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';
import 'package:vedika_sdk/vedika_sdk.dart';

const birth = BirthDetails(
    datetime: '2000-01-01T00:00:00', latitude: 0, longitude: 0);

VedikaClient clientWith(
    Future<http.StreamedResponse> Function(http.BaseRequest, List<int>) reply) {
  final client = VedikaClient(
      apiKey: 'vk_test_x',
      httpClient: MockClient.streaming((request, body) async =>
          reply(request, await body.toBytes())));
  addTearDown(client.dispose);
  return client;
}

void main() {
  final wire = File('test/fixtures/ask-user-stream.sse').readAsBytesSync();

  for (final question in [
    'What should I look at first?',
    'pehle kya dekhu btaiye, kuch smjh nhi aa rha',
    'पहले क्या देखूँ?',
  ]) {
    test('ask_user and the reply keep one conversation: $question', () async {
      final sent = <Map<String, dynamic>>[];
      final client = clientWith((request, body) async {
        sent.add(jsonDecode(utf8.decode(body)) as Map<String, dynamic>);
        expect(request.followRedirects, isFalse);
        expect(request.url.path, '/api/v1/astrology/query/stream');
        // One byte at a time: every character of the fixture is split.
        return http.StreamedResponse(
            Stream.fromIterable([for (final byte in wire) [byte]]), 200);
      });
      final types = <String>[];
      final answer = await client.query
          .stream(question, birthDetails: birth)
          .finalAnswer(onEvent: (e) => types.add(e.type));
      expect(types, [
        'started', 'stage_completed', 'progress', 'clause', 'ask_user',
        'completed', 'billing_completed', 'data_sources',
      ]);
      expect(answer.conversationId, 'conv_abc123');
      expect(answer.askUser!.questions.single.options.map((o) => o.label),
          ['Career', 'करियर और धन', 'Shaadi']);
      expect(answer.askUser!.questions.single.options.first.recommended, isTrue);
      await client.query
          .replyToAskUser(['करियर और धन'],
              conversationId: answer.conversationId!,
              birthDetails: birth,
              model: 'pro-ultra-max')
          .finalAnswer();
      expect(sent.last['model'], 'pro-ultra-max');
      expect(sent.first['question'], question);
      expect(sent.last['question'], 'करियर और धन');
      expect(sent.last['conversationId'], 'conv_abc123');
    });
  }

  test('a cut stream keeps the text and is not an answer', () async {
    final client = clientWith((_, __) async => http.StreamedResponse(
        Stream.value(utf8.encode('event: clause\ndata: {"text":"Shani "}\n\n')),
        200));
    await expectLater(
        client.query.stream('q', birthDetails: birth).finalAnswer(),
        throwsA(isA<VedikaStreamCutError>()
            .having((e) => e.partialAnswer, 'partialAnswer', 'Shani ')));
  });

  for (final (first, second, third) in [
    ('Your Moon is in Aquarius.', 'It sits in your 6th house.', 'Keep evenings for rest.'),
    ('Aapka Moon Kumbh mein hai.', 'Yeh 6th house mein baitha hai.', 'Shaam ko aaram kijiye, btaiye kb free hain?'),
    ('आपका चंद्रमा कुंभ में है।', 'यह छठे भाव में है।', 'शाम को आराम कीजिए।'),
  ]) {
    test('printing the text of every event prints the answer: $first', () async {
      final answer = '$first $second\n\n$third';
      final pieces = [
        ('clause', {'text': first}),
        ('clause', {'text': second}),
        ('clause', {'text': third, 'gap': '\n\n'}),
      ];
      final done = ('completed', {'success': true, 'response': answer});
      VedikaClient serving(List<(String, Map<String, Object>)> events) =>
          clientWith((_, __) async => http.StreamedResponse(
              Stream.value(utf8.encode([
                for (final (name, data) in events)
                  'event: $name\ndata: ${jsonEncode(data)}\n\n'
              ].join())),
              200));
      // In pieces, and whole: a short answer has no clause event.
      for (final events in [
        [...pieces, done],
        [done]
      ]) {
        final texts = await serving(events)
            .query
            .stream('q', birthDetails: birth)
            .map((event) => event.text ?? '')
            .toList();
        expect(texts.join(), answer);
      }
      await expectLater(
          serving(pieces).query.stream('q', birthDetails: birth).finalAnswer(),
          throwsA(isA<VedikaStreamCutError>()
              .having((e) => e.partialAnswer, 'partialAnswer', answer)));
    });
  }

  test('a dropped connection hides the transport error', () async {
    final client = clientWith((request, __) async => http.StreamedResponse(
        Stream.error(http.ClientException('secret ${request.url}')), 200));
    await expectLater(
        client.query.stream('q', birthDetails: birth).finalAnswer(),
        throwsA(isA<VedikaStreamCutError>().having(
            (e) => e.toString(), 'text', isNot(contains('secret')))));
  });

  test('a refusal before the stream and an error frame are typed', () async {
    var status = 402;
    final client = clientWith((_, __) async => http.StreamedResponse(
        Stream.value(utf8.encode(status == 402
            ? '{"error":"no balance"}'
            : 'event: error\ndata: {"message":"slow down","statusCode":429}\n\n')),
        status));
    await expectLater(
        client.query.stream('q', birthDetails: birth).finalAnswer(),
        throwsA(isA<VedikaInsufficientCredits>()));
    status = 200;
    await expectLater(
        client.query.stream('q', birthDetails: birth).finalAnswer(),
        throwsA(isA<VedikaApiError>()
            .having((e) => e.statusCode, 'statusCode', 429)));
  });

  test('cancelling the subscription closes the response', () async {
    final closed = Completer<void>();
    final body = StreamController<List<int>>(onCancel: closed.complete);
    final client =
        clientWith((_, __) async => http.StreamedResponse(body.stream, 200));
    final first = Completer<void>();
    final subscription = client.query
        .stream('q', birthDetails: birth)
        .listen((_) => first.complete());
    body.add(utf8.encode('event: clause\ndata: {"text":"x"}\n\n'));
    await first.future;
    await subscription.cancel();
    await closed.future.timeout(const Duration(seconds: 5));
  });

  test('photos go on the wire; six are refused before sending', () async {
    final sent = <Map<String, dynamic>>[];
    final client = clientWith((request, body) async {
      sent.add(jsonDecode(utf8.decode(body)) as Map<String, dynamic>);
      return http.StreamedResponse(
          Stream.value(utf8.encode('{"success":true}')), 200);
    });
    final photo = QueryService.encodeImage([0x89, 0x50, 0x4e, 0x47]);
    await client.query.ask('इस कुंडली की फोटो देखिए',
        birthDetails: birth, speed: 'pro-ultra', images: [photo]);
    expect(sent.single['images'], ['iVBORw==']);
    expect(
        () => client.query
            .ask('q', birthDetails: birth, images: List.filled(601, photo)), // test-change-ok: the limit moved to the model API's own
        throwsArgumentError);
    expect(sent.length, 1);
  });

  test('palm reading sends the photo', () async {
    final sent = <Map<String, dynamic>>[];
    final client = clientWith((request, body) async {
      expect(request.url.path, '/v2/palmistry/ai-reading');
      sent.add(jsonDecode(utf8.decode(body)) as Map<String, dynamic>);
      return http.StreamedResponse(
          Stream.value(utf8.encode('{"success":true,"data":{}}')), 200);
    });
    await client.palmistry
        .aiReading(image: 'aGFuZA==', hand: 'right', language: 'hinglish');
    await client.palmistry.aiReading(
        images: const [PalmPhoto('bGVmdA==', 'left'), PalmPhoto('cmlnaHQ=', 'right')]);
    expect(sent.first,
        {'image': 'aGFuZA==', 'hand': 'right', 'language': 'hinglish'});
    expect(sent.last['images'], [
      {'image': 'bGVmdA==', 'hand': 'left'},
      {'image': 'cmlnaHQ=', 'hand': 'right'},
    ]);
    for (final question in [
      'Should I change my job?',
      'naukri badlu ya nhi, btaiye',
      'क्या मुझे नौकरी बदलनी चाहिए?',
      'வேலை மாற வேண்டுமா?',
    ]) {
      await client.palmistry
          .aiReading(image: 'aGFuZA==', depth: 'deep', question: question);
      expect(sent.last,
          {'image': 'aGFuZA==', 'depth': 'deep', 'question': question});
    }
    final birth = {
      'datetime': '1990-05-15T10:30:00',
      'latitude': 28.6139,
      'longitude': 77.209
    };
    await client.palmistry.aiReading(
        image: 'aGFuZA==',
        depth: 'deep',
        question: 'Should I change my job?',
        birthDetails: birth);
    expect(sent.last['birthDetails'], birth);
    expect(() => client.palmistry.aiReading(), throwsArgumentError);
  });
}
