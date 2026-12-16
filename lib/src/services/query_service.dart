import 'dart:convert';

import '../client.dart';
import '../models/answer.dart';
import '../models/common.dart';

/// Ask Vedika questions in plain language, in one reply or as a live stream.
class QueryService {
  final VedikaClient _client;
  QueryService(this._client);

  /// The most photos one question takes.
  static const int maxImages = 5;

  /// A photo for `images`: JPEG, PNG, WebP or GIF, 5 MB or smaller.
  static String encodeImage(List<int> bytes) {
    if (bytes.isEmpty) {
      throw ArgumentError.value(bytes, 'bytes', 'the photo is empty');
    }
    return base64Encode(bytes);
  }

  Map<String, dynamic> _body(
    String question,
    BirthDetails birthDetails,
    String? language,
    String? conversationId,
    String? system,
    String? speed,
    List<String>? images,
  ) {
    if (images != null && images.length > maxImages) {
      throw ArgumentError.value(images.length, 'images',
          'send at most $maxImages images per question');
    }
    return {
      'question': question,
      'birthDetails': birthDetails.toJson(),
      if (language != null) 'language': language,
      if (conversationId != null) 'conversationId': conversationId,
      if (system != null) 'system': system,
      if (speed != null) 'speed': speed,
      if (images != null && images.isNotEmpty) 'images': images,
    };
  }

  /// Ask and wait for the whole answer.
  ///
  /// [images] are base64 (see [encodeImage]), data URIs or public https URLs
  /// and need `speed: 'pro-ultra'`. A refused photo is not charged and carries
  /// an `IMAGE_INPUT_*` code on the error.
  Future<Map<String, dynamic>> ask(
    String question, {
    required BirthDetails birthDetails,
    String? language,
    String? conversationId,
    String? system,
    String? speed,
    List<String>? images,
  }) =>
      _client.post(
          '/api/v1/astrology/query',
          _body(question, birthDetails, language, conversationId, system, speed,
              images),
          timeout: const Duration(seconds: 120));

  /// Ask and read the answer as named events. Cancelling the subscription
  /// stops the request. On Flutter web the events arrive together at the end.
  ///
  /// ```dart
  /// final answer = await vedika.query
  ///     .stream(question, birthDetails: birth)
  ///     .finalAnswer(onEvent: (e) => print(e.text ?? ''));
  /// ```
  Stream<VedikaStreamEvent> stream(
    String question, {
    required BirthDetails birthDetails,
    String? language,
    String? conversationId,
    String? system,
    String? speed,
    List<String>? images,
  }) =>
      _client.postEvents(
          '/api/v1/astrology/query/stream',
          _body(question, birthDetails, language, conversationId, system, speed,
              images));

  /// Answer an `ask_user` question: the picked label(s), or the user's own
  /// words, sent as the next turn of [conversationId].
  Stream<VedikaStreamEvent> replyToAskUser(
    List<String> picks, {
    required String conversationId,
    required BirthDetails birthDetails,
    String? language,
    String? system,
    String? speed,
  }) =>
      stream(askUserReplyText(picks),
          birthDetails: birthDetails,
          conversationId: conversationId,
          language: language,
          system: system,
          speed: speed);
}
