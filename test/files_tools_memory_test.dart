import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';
import 'package:vedika_sdk/vedika_sdk.dart';

const birth = BirthDetails(
    datetime: '1990-06-15T14:30:00+05:30', latitude: 28.6139, longitude: 77.209);

// English, Hinglish with dropped vowels, Hindi and Tamil.
const questions = [
  'What did this reading say about my career?',
  'is reading me career ka kya likha h, btaiye',
  'इस रीडिंग में करियर के बारे में क्या लिखा है?',
  'இந்த வாசிப்பில் தொழில் பற்றி என்ன எழுதியுள்ளது?',
];

const emptySchema = <String, dynamic>{
  'type': 'object',
  'additionalProperties': false,
  'properties': <String, dynamic>{},
};

/// The parts an answer can carry beside [words].
Map<String, Object> besideParts(String words) => {
      'toolUse': {
        'stopReason': 'tool_use',
        'toolTurnId': 'turn_1',
        'toolUses': [
          {
            'id': 'call_1',
            'name': 'saved_dates',
            'input': {'year': 2027}
          },
          {
            'id': 'call_2',
            'name': 'left_click',
            'toolsetName': 'computer',
            'input': <String, dynamic>{}
          }
        ],
      },
      'chart': {
        'type': 'natal',
        'title': words,
        'alt': 'Saturn in house 10',
        'mimeType': 'image/svg+xml',
        'dataUrl': 'data:image/svg+xml;base64,PHN2Zy8+',
      },
      'file': {
        'format': 'file',
        'id': 'file_1',
        'title': words,
        'mimeType': 'text/csv',
        'sizeBytes': 12,
      },
      'card': {
        'tool': 'vedika_dasha',
        'data': {'current': words}
      },
      'webSearch': {
        'searches': 2,
        'pagesRead': 1,
        'priceUsd': 0.04,
        'sources': [
          {'url': 'https://example.com/tithi', 'title': words}
        ],
      },
      'askUser': {
        'call_id': 'call_2',
        'questions': [
          {
            'id': 'q1',
            'header': 'Focus',
            'question': words,
            'multi_select': false,
            'options': [
              {'label': words, 'recommended': true}
            ],
          }
        ],
      },
    };

void main() {
  final seen = <(String, String, Object?)>[];

  VedikaClient clientReplying(String body,
      {int status = 200, String type = 'application/json'}) {
    seen.clear();
    final client = VedikaClient(
        apiKey: 'vk_test_x',
        httpClient: MockClient.streaming((request, stream) async {
          final sent = await stream.toBytes();
          seen.add((
            request.method,
            request.url.path,
            sent.isEmpty ? null : jsonDecode(utf8.decode(sent))
          ));
          return http.StreamedResponse(
              Stream.value(utf8.encode(body)), status,
              headers: {'content-type': type});
        }));
    addTearDown(client.dispose);
    return client;
  }

  String frames(List<(String, Object?)> events) => [
        for (final (name, data) in events)
          'event: $name\ndata: ${jsonEncode(data)}\n\n'
      ].join();

  for (final question in questions) {
    test('every setting goes on the wire under its API name: $question',
        () async {
      final client = clientReplying('{"success":true}');
      await client.query.ask(
        question,
        birthDetails: birth,
        speed: 'pro-ultra',
        systemPrompt: question,
        promptSystem: 'kp',
        responseFormat: 'json_schema',
        responseSchema: emptySchema,
        thinkingSummary: true,
        vastuContext: {'facing': 'north'},
        webSearch: false,
        memoryUserId: 'user:42@app',
        attachments: [
          const VedikaFile(
              title: 'reading-2024.pdf',
              mediaType: 'application/pdf',
              data: [0x25, 0x50, 0x44, 0x46, 0x2d, 0x31, 0x2e, 0x37]),
          VedikaFile(mediaType: 'text/plain', data: utf8.encode(question)),
        ],
        show: ['chart', 'card', 'file'],
        tools: [
          const VedikaTool(
              name: 'saved_dates',
              description: 'The dates this person saved in the app.',
              inputSchema: emptySchema),
        ],
        toolTurnId: 'turn_1',
        toolResults: [
          const VedikaToolResult(toolUseId: 'call_1', content: {
            'dates': ['2027-02-14']
          }),
          VedikaToolResult(
              toolUseId: 'call_2', content: question, isError: true),
        ],
      );
      expect(seen.single.$3, {
        'question': question,
        'birthDetails': birth.toJson(),
        'speed': 'pro-ultra',
        'systemPrompt': question,
        'promptSystem': 'kp',
        'responseFormat': 'json_schema',
        'responseSchema': emptySchema,
        'thinkingSummary': true,
        'vastuContext': {'facing': 'north'},
        'webSearch': false,
        'memoryUserId': 'user:42@app',
        'attachments': [
          {
            'type': 'document',
            'title': 'reading-2024.pdf',
            'source': {
              'type': 'base64',
              'media_type': 'application/pdf',
              'data': 'JVBERi0xLjc='
            }
          },
          {
            'type': 'document',
            'source': {
              'type': 'text',
              'media_type': 'text/plain',
              'data': question
            }
          },
        ],
        'show': ['chart', 'card', 'file'],
        'tools': [
          {
            'name': 'saved_dates',
            'description': 'The dates this person saved in the app.',
            'inputSchema': emptySchema
          }
        ],
        'toolTurnId': 'turn_1',
        'toolResults': [
          {
            'toolUseId': 'call_1',
            'content': {
              'dates': ['2027-02-14']
            }
          },
          {'toolUseId': 'call_2', 'content': question, 'isError': true},
        ],
      });
    });

    test(
        'typed tool, toolChoice, a linked PDF and the caller\'s key go on ask '
        'and stream: $question', () async {
      final keys = <String?>[];
      final bodies = <Object?>[];
      final client = VedikaClient(
          apiKey: 'vk_test_x',
          httpClient: MockClient.streaming((request, stream) async {
            keys.add(request.headers['Idempotency-Key']);
            bodies.add(jsonDecode(utf8.decode(await stream.toBytes())));
            final body = request.url.path.endsWith('/stream')
                ? frames([
                    ('completed', {'response': 'ok'})
                  ])
                : '{"success":true}';
            return http.StreamedResponse(Stream.value(utf8.encode(body)), 200);
          }));
      addTearDown(client.dispose);
      const link = 'https://example.com/reading.pdf';
      const files = [VedikaFile.link(link, title: 'r.pdf')];
      const tools = [
        VedikaTool.typed(
            type: 'computer_20250124',
            name: 'computer',
            extra: {'display_width_px': 1024}),
        VedikaTool(
            name: 'saved_dates',
            description: 'Saved dates.',
            inputSchema: emptySchema,
            extra: {'strict': true}),
        VedikaTool.typed(type: 'computer_toolset_20260801'),
      ];
      final blocks = [
        {'type': 'text', 'text': question}
      ];
      final results = [VedikaToolResult(toolUseId: 'call_1', content: blocks)];

      await client.query.ask(question,
          birthDetails: birth,
          attachments: files,
          tools: tools,
          toolTurnId: 'turn_1',
          toolResults: results,
          toolChoice: {'type': 'any'},
          maxTokens: 900,
          effort: 'high',
          model: 'pro-ultra',
          thinking: {'type': 'disabled'},
          detail: 'brief',
          stop: ['END'],
          idempotencyKey: 'order-0000000000000001');
      await client.query
          .stream(question,
              birthDetails: birth,
              attachments: files,
              tools: tools,
              toolTurnId: 'turn_1',
              toolResults: results,
              toolChoice: {'type': 'any'},
              maxTokens: 900,
              effort: 'high',
              model: 'pro-ultra',
              thinking: {'type': 'disabled'},
              detail: 'brief',
              stop: ['END'],
              idempotencyKey: 'order-0000000000000002')
          .finalAnswer();

      expect(keys, ['order-0000000000000001', 'order-0000000000000002']);
      final expected = {
        'question': question,
        'birthDetails': birth.toJson(),
        'attachments': [
          {
            'type': 'document',
            'title': 'r.pdf',
            'source': {'type': 'url', 'url': link}
          }
        ],
        'tools': [
          {
            'type': 'computer_20250124',
            'name': 'computer',
            'display_width_px': 1024
          },
          {
            'name': 'saved_dates',
            'description': 'Saved dates.',
            'inputSchema': emptySchema,
            'strict': true
          },
          {'type': 'computer_toolset_20260801'},
        ],
        'toolTurnId': 'turn_1',
        'toolResults': [
          {'toolUseId': 'call_1', 'content': blocks}
        ],
        'toolChoice': {'type': 'any'},
        'maxTokens': 900,
        'effort': 'high',
        'model': 'pro-ultra',
        'thinking': {'type': 'disabled'},
        'detail': 'brief',
        'stop': ['END'],
      };
      expect(bodies, [expected, expected]);
    });

    test('a setting that was not set is not sent: $question', () async {
      final client = clientReplying('{"success":true}');
      await client.query.ask(question,
          birthDetails: birth, attachments: [], show: [], tools: []);
      expect(
          seen.single.$3, {'question': question, 'birthDetails': birth.toJson()});
    });

    test('what comes beside the words is the same streamed or not: $question',
        () async {
      final parts = besideParts(question);
      void expectParts(VedikaAnswer answer, String? limited) {
        expect(answer.answer, question);
        expect(answer.toolCalls!.turnId, 'turn_1');
        expect(answer.toolCalls!.calls.first.id, 'call_1');
        expect(answer.toolCalls!.calls.first.name, 'saved_dates');
        expect(answer.toolCalls!.calls.first.input, {'year': 2027});
        expect(answer.toolCalls!.calls.map((call) => call.toolsetName),
            [null, 'computer']);
        expect(answer.charts.single.type, 'natal');
        expect(answer.charts.single.title, question);
        expect(answer.charts.single.alt, 'Saturn in house 10');
        expect(answer.charts.single.mimeType, 'image/svg+xml');
        expect(answer.charts.single.dataUrl,
            'data:image/svg+xml;base64,PHN2Zy8+');
        expect(answer.cards.single.tool, 'vedika_dasha');
        expect(answer.cards.single.data, {'current': question});
        expect(answer.files.single.format, 'file');
        expect(answer.files.single.id, 'file_1');
        expect(answer.files.single.title, question);
        expect(answer.files.single.mimeType, 'text/csv');
        expect(answer.files.single.sizeBytes, 12);
        expect(answer.webSearch!.searches, 2);
        expect(answer.webSearch!.pagesRead, 1);
        expect(answer.webSearch!.priceUsd, 0.04);
        expect(answer.webSearch!.sources.single.url,
            'https://example.com/tithi');
        expect(answer.webSearch!.sources.single.title, question);
        expect(answer.limitedReason, limited);
        expect(answer.askUser!.questions.single.question, question);
      }

      final whole = clientReplying(jsonEncode({
        'success': true,
        'response': question,
        ...parts['toolUse'] as Map<String, Object>,
        'charts': [parts['chart']],
        'cards': [parts['card']],
        'files': [parts['file']],
        'webSearch': parts['webSearch'],
        'answerLimited': {'reason': 'time'},
        'askUser': parts['askUser'],
      }));
      final asked = VedikaAnswer.fromJson(await whole.query
          .ask(question, birthDetails: birth, speed: 'pro-ultra'));
      expectParts(asked, 'time');
      expect(asked.thinkingSummary, isNull);

      final streamed = clientReplying(frames([
        ('chart', parts['chart']),
        ('card', parts['card']),
        ('file', parts['file']),
        ('tool_use_delta',
            {'id': 'call_1', 'name': 'saved_dates', 'partialJson': ''}),
        ('web_search', parts['webSearch']),
        ('clause', {'text': question}),
        ('thinking_summary', {'text': 'Lagna dekha.'}),
        ('answer_limited', {'reason': 'length'}),
        ('tool_use', parts['toolUse']),
        ('ask_user', parts['askUser']),
        ('completed', {'success': true, 'response': question}),
      ]));
      final types = <String>[];
      final answer = await streamed.query
          .stream(question, birthDetails: birth, thinkingSummary: true)
          .finalAnswer(onEvent: (event) => types.add(event.type));
      expect(types, [
        'chart', 'card', 'file', 'tool_use_delta', 'web_search', 'clause',
        'thinking_summary',
        'answer_limited', 'tool_use', 'ask_user', 'completed',
      ]);
      expectParts(answer, 'length');
      expect(answer.thinkingSummary, 'Lagna dekha.');
    });

    test('a part that cannot be read keeps the words: $question', () async {
      final whole = clientReplying(jsonEncode({
        'response': question,
        'toolUses': {'id': 1},
        'charts': 'none',
        'cards': [
          1,
          {'tool': 2}
        ],
        'webSearch': 'none',
        'askUser': 5,
        'answerLimited': <Object>[],
      }));
      final asked = VedikaAnswer.fromJson(
          await whole.query.ask(question, birthDetails: birth));
      final streamed = clientReplying(frames([
        ('chart', 'none'),
        ('card', 7),
        ('file', 7),
        ('web_search', <Object>[]),
        ('tool_use', {'toolUses': 'none'}),
        ('answer_limited', null),
        ('thinking_summary', {'text': 3}),
        ('clause', {'text': question}),
        ('completed', {'success': true, 'response': question}),
      ]));
      final answer = await streamed.query
          .stream(question, birthDetails: birth)
          .finalAnswer();
      for (final result in [asked, answer]) {
        expect(result.answer, question);
        expect(result.toolCalls, isNull);
        expect(result.charts, isEmpty);
        expect(result.cards, isEmpty);
        expect(result.files, isEmpty);
        expect(result.webSearch, isNull);
        expect(result.askUser, isNull);
        expect(result.limitedReason, isNull);
        expect(result.thinkingSummary, isNull);
      }
    });

    test('memory is read, replaced and deleted: $question', () async {
      const path = '/api/v1/memory/user%3A42%40app';
      final client = clientReplying(jsonEncode({
        'memoryUserId': 'user:42@app',
        'text': question,
        'updatedAt': '2026-12-22T10:00:00+00:00',
      }));
      expect((await client.query.getMemory('user:42@app'))['text'], question);
      expect(seen.single, ('GET', path, null));
      seen.clear();
      await client.query.replaceMemory('user:42@app', question);
      expect(seen.single.$1, 'PUT');
      expect(seen.single.$2, path);
      expect(seen.single.$3, {'text': question});
      seen.clear();
      await client.query.deleteMemory('user:42@app');
      expect(seen.single, ('DELETE', path, null));
      seen.clear();
      await client.query.deleteConversation('conv/1');
      expect(seen.single, ('DELETE', '/api/v1/conversations/conv%2F1', null));
    });
  }

  test('a reply that names no charset keeps its letters', () async {
    for (final words in questions) {
      final reply = await clientReplying(jsonEncode({'response': words}))
          .query
          .ask('q', birthDetails: birth);
      expect(VedikaAnswer.fromJson(reply).answer, words);
      expect(await clientReplying(words, type: 'text/html').getRaw('/widget'),
          words);
    }
  });

  test('a file or an id that cannot be sent is refused before sending', () {
    final client = clientReplying('{"success":true}');
    const file = VedikaFile(mediaType: 'text/plain', data: [49]);
    for (final attachments in [
      // test-change-ok: the limit moved to the model API's own
      const [VedikaFile(mediaType: 'text/plain', data: [])],
      const [VedikaFile(mediaType: '', data: [49])],
      const [
        VedikaFile(mediaType: 'text/csv', data: [0xff, 0xfe, 0x00])
      ],
    ]) {
      expect(
          () => client.query
              .ask('q', birthDetails: birth, attachments: attachments),
          throwsArgumentError);
      expect(
          () => client.query
              .stream('q', birthDetails: birth, attachments: attachments),
          throwsArgumentError);
    }
    for (final id in ['', ' ', '.', '..']) {
      expect(() => client.query.getMemory(id), throwsArgumentError);
      expect(() => client.query.replaceMemory(id, 'x'), throwsArgumentError);
      expect(() => client.query.deleteMemory(id), throwsArgumentError);
      expect(() => client.query.deleteConversation(id), throwsArgumentError);
    }
    expect(seen, isEmpty);
  });
}
