import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';
import 'package:vedika_sdk/vedika_sdk.dart';

const birth = BirthDetails(
    datetime: '1990-06-15T14:30:00+05:30', latitude: 28.6139, longitude: 77.209);

void main() {
  const skills = {
    'skills': [
      {'skill_id': 'pdf', 'version': 'latest'}
    ],
    'id': 'cont_1',
  };

  for (final question in [
    'Make my chart a PDF',
    'meri kundli ka pdf bna do, btaiye',
    'मेरी कुंडली की PDF बना दीजिए',
    'என் ஜாதகத்தை PDF ஆக்குங்கள்',
  ]) {
    test('the container is sent as written: $question', () async {
      final sent = <Object?>[];
      final client = VedikaClient(
          apiKey: 'vk_test_x',
          httpClient: MockClient.streaming((request, stream) async {
            sent.add(jsonDecode(utf8.decode(await stream.toBytes()))['container']);
            final streamed = request.url.path.endsWith('/stream');
            return http.StreamedResponse(
                Stream.value(utf8.encode(streamed
                    ? 'event: completed\ndata: {"response":"ok"}\n\n'
                    : '{"response":"ok"}')),
                200,
                headers: {
                  'content-type':
                      streamed ? 'text/event-stream' : 'application/json'
                });
          }));
      addTearDown(client.dispose);
      for (final Object container in [skills, 'cont_abc123']) {
        sent.clear();
        await client.query
            .ask(question, birthDetails: birth, container: container);
        await client.query
            .stream(question, birthDetails: birth, container: container)
            .drain<void>();
        expect(sent, [container, container]);
      }
    });
  }

  test('a file comes back byte for byte, and a missing one throws', () async {
    final file = [0x25, 0x50, 0x00, 0xff, 0xfe, 0x20];
    final seen = <String>[];
    final client = VedikaClient(
        apiKey: 'vk_test_x',
        httpClient: MockClient((request) async {
          seen.add('${request.method} ${request.url.path} '
              '${request.headers['Authorization']}');
          return request.url.path.contains('missing')
              ? http.Response('{"error":"No such file"}', 404)
              : http.Response.bytes(file, 200);
        }));
    addTearDown(client.dispose);
    expect(await client.query.downloadFile('file_a b?'), file);
    expect(seen.single,
        'GET /v1/files/file_a%20b%3F/content Bearer vk_test_x');
    await expectLater(client.query.downloadFile('missing'),
        throwsA(isA<VedikaApiError>().having((e) => e.statusCode, 'status', 404)));
  });
}
