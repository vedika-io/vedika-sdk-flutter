import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';
import 'package:vedika_sdk/vedika_sdk.dart';

void main() {
  final seen = <(String, Uri, String)>[];

  VedikaClient clientReplying(Object body) {
    seen.clear();
    final client = VedikaClient(
        apiKey: 'vk_test_x',
        httpClient: MockClient((request) async {
          seen.add((request.method, request.url, request.body));
          return http.Response.bytes(utf8.encode(jsonEncode(body)), 200,
              headers: {'content-type': 'application/json'});
        }));
    addTearDown(client.dispose);
    return client;
  }

  test('chats are listed page by page', () async {
    final client = clientReplying({
      'success': true,
      'data': {'conversations': <Object>[], 'nextCursor': null}
    });
    await client.conversations.list();
    await client.conversations.list(limit: 50, cursor: 'c1+/=2');
    expect(seen.map((call) => call.$2.path).toSet(), {'/api/v1/conversations'});
    expect(seen[0].$2.queryParameters, isEmpty);
    expect(seen[1].$2.queryParameters, {'limit': '50', 'cursor': 'c1+/=2'});
  });

  for (final words in [
    'When should I marry?',
    'shadi kb hogi btaiye',
    'मेरी शादी कब होगी?',
    'என் திருமணம் எப்போது?'
  ]) {
    test('a chat is read with its messages: $words', () async {
      final client = clientReplying({
        'success': true,
        'data': {
          'conversationId': 'conv_1',
          'messages': [
            {'role': 'user', 'content': words}
          ]
        }
      });
      final chat = await client.conversations.get('conv_1');
      expect(jsonEncode(chat), contains(words));
      expect(seen.single.$1, 'GET');
      expect(seen.single.$2.path, '/api/v1/conversations/conv_1');
    });
  }

  test('a chat is kept, compacted and deleted', () async {
    final client = clientReplying({'success': true});
    await client.conversations.extend('conv_1');
    await client.conversations.extend('conv_1', hours: 720);
    await client.conversations.compact('conv_1');
    await client.conversations.delete('conv_1');
    expect([
      for (final (method, url, _) in seen) '$method ${url.path}'
    ], [
      'POST /api/v1/conversations/conv_1/extend',
      'POST /api/v1/conversations/conv_1/extend',
      'POST /api/v1/conversations/conv_1/compact',
      'DELETE /api/v1/conversations/conv_1',
    ]);
    expect(jsonDecode(seen[0].$3), {'hours': 24});
    expect(jsonDecode(seen[1].$3), {'hours': 720});
  });

  test('an empty id is refused before anything is sent', () {
    final client = clientReplying({'success': true});
    expect(() => client.conversations.get(' '), throwsArgumentError);
    expect(seen, isEmpty);
  });
}
