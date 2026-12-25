import '../client.dart';

/// The chats the API keeps. Ask with a `conversationId` to go on with one.
/// All of these calls are free.
class ConversationService {
  final VedikaClient _client;

  ConversationService(this._client);

  /// The chats that are still open, the latest first, in `data.conversations`.
  /// Without a [limit] the API gives 10; the most is 100. For the next page
  /// pass `data.nextCursor` unchanged, also after an empty page; stop when it
  /// is null.
  Future<Map<String, dynamic>> list({int? limit, String? cursor}) {
    final query = {
      if (limit != null) 'limit': '$limit',
      if (cursor != null) 'cursor': cursor,
    };
    return _client.get('/api/v1/conversations',
        queryParams: query.isEmpty ? null : query);
  }

  /// One chat with its messages, in `data`. `hasSummarizedContext` says that
  /// older messages were made into a summary, so `messages` is not all of them.
  Future<Map<String, dynamic>> get(String conversationId) =>
      _client.get('/api/v1/conversations/${_segment(conversationId)}');

  /// Keep a chat for that many [hours] more, from 1 to 8760. A chat that has
  /// already expired is not opened again: the error's `code` is
  /// `CONVERSATION_EXPIRED`.
  Future<Map<String, dynamic>> extend(String conversationId,
          {int hours = 24}) =>
      _client.post('/api/v1/conversations/${_segment(conversationId)}/extend',
          {'hours': hours});

  /// Make the older messages of a long chat into a summary now. The API does it
  /// by itself when a chat needs it. `reason` is `compacted`,
  /// `nothing_to_compact`, `not_available` or `failed`.
  Future<Map<String, dynamic>> compact(String conversationId) => _client
      .post('/api/v1/conversations/${_segment(conversationId)}/compact', {});

  /// Delete one chat.
  Future<Map<String, dynamic>> delete(String conversationId) =>
      _client.delete('/api/v1/conversations/${_segment(conversationId)}');

  /// [id] as one escaped path segment.
  static String _segment(String id) {
    if (id.trim().isEmpty || id == '.' || id == '..') {
      throw ArgumentError.value(id, 'conversationId', 'is empty or not an id');
    }
    return Uri.encodeComponent(id);
  }
}

/// `client.conversations`.
extension VedikaConversations on VedikaClient {
  /// The chats the API keeps.
  ConversationService get conversations => ConversationService(this);
}
