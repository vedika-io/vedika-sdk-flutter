import 'dart:convert';
import 'dart:typed_data';

import '../client.dart';
import '../models/answer.dart';
import '../models/beside.dart';
import '../models/common.dart';

/// Ask Vedika questions in plain language, in one reply or as a live stream.
class QueryService {
  final VedikaClient _client;
  QueryService(this._client);

  /// The most photos one question takes.
  static const int maxImages = 600;

  /// A photo for `images`: JPEG, PNG, WebP or GIF, 10 MB or smaller as base64.
  static String encodeImage(List<int> bytes) {
    if (bytes.isEmpty) {
      throw ArgumentError.value(bytes, 'bytes', 'the photo is empty');
    }
    return base64Encode(bytes);
  }

  Map<String, dynamic> _body(
    String question, {
    required BirthDetails birthDetails,
    String? language,
    String? conversationId,
    String? system,
    String? speed,
    List<String>? images,
    String? systemPrompt,
    String? promptSystem,
    String? responseFormat,
    Map<String, dynamic>? responseSchema,
    bool? thinkingSummary,
    Map<String, dynamic>? vastuContext,
    bool? webSearch,
    String? memoryUserId,
    List<VedikaFile>? attachments,
    List<String>? show,
    List<VedikaTool>? tools,
    String? toolTurnId,
    List<VedikaToolResult>? toolResults,
    Map<String, dynamic>? toolChoice,
    int? maxTokens,
    String? effort,
    String? model,
    Map<String, dynamic>? thinking,
    String? detail,
    List<String>? stop,
    Object? container,
  }) {
    if (images != null && images.length > maxImages) {
      throw ArgumentError.value(images.length, 'images',
          'send at most $maxImages images per question');
    }
    if (attachments != null) {
      for (final file in attachments) {
        file.check();
      }
    }
    return {
      'question': question,
      'birthDetails': birthDetails.toJson(),
      if (language != null) 'language': language,
      if (conversationId != null) 'conversationId': conversationId,
      if (system != null) 'system': system,
      if (speed != null) 'speed': speed,
      if (images != null && images.isNotEmpty) 'images': images,
      if (systemPrompt != null) 'systemPrompt': systemPrompt,
      if (promptSystem != null) 'promptSystem': promptSystem,
      if (responseFormat != null) 'responseFormat': responseFormat,
      if (responseSchema != null) 'responseSchema': responseSchema,
      if (thinkingSummary != null) 'thinkingSummary': thinkingSummary,
      if (vastuContext != null) 'vastuContext': vastuContext,
      if (webSearch != null) 'webSearch': webSearch,
      if (memoryUserId != null) 'memoryUserId': memoryUserId,
      if (attachments != null && attachments.isNotEmpty)
        'attachments': [for (final file in attachments) file.toJson()],
      if (show != null && show.isNotEmpty) 'show': show,
      if (tools != null && tools.isNotEmpty)
        'tools': [for (final tool in tools) tool.toJson()],
      if (toolTurnId != null) 'toolTurnId': toolTurnId,
      if (toolResults != null && toolResults.isNotEmpty)
        'toolResults': [for (final result in toolResults) result.toJson()],
      if (toolChoice != null) 'toolChoice': toolChoice,
      if (maxTokens != null) 'maxTokens': maxTokens,
      if (effort != null) 'effort': effort,
      if (model != null) 'model': model,
      if (thinking != null) 'thinking': thinking,
      if (detail != null) 'detail': detail,
      if (stop != null && stop.isNotEmpty) 'stop': stop,
      if (container != null) 'container': container,
    };
  }

  /// Ask and wait for the whole answer. `VedikaAnswer.fromJson` reads it with
  /// the same fields a streamed answer has.
  ///
  /// [images] are base64 (see [encodeImage]), data URIs or public https URLs.
  /// A refused photo is not charged and carries
  /// an `IMAGE_INPUT_*` code on the error.
  ///
  /// [systemPrompt] is your own instructions for the answer and [promptSystem]
  /// another way to choose the chart system: `vedic`, `western`, `kp` or `vastu`. [responseSchema] is the JSON Schema of the
  /// answer, with `responseFormat: 'json_schema'`. [vastuContext] is a Vastu
  /// report the question is about. [thinkingSummary] asks for a short note on
  /// how the model reasoned, which only [stream] gives.
  ///
  /// A question can also carry [attachments] (files to read with the
  /// question), [show] (what your app can show beside the answer: `chart`,
  /// `art`, `card`, `questions`), [memoryUserId] (your own id for the end user; see
  /// [getMemory]), [tools] (your own tools), and [toolTurnId] with
  /// [toolResults] to send back what your tools gave. A file that cannot be
  /// sent throws [ArgumentError] before anything is sent.
  ///
  /// [toolChoice] is the model API's own object, such as `{'type': 'auto'}`.
  /// [maxTokens], [effort] (`low`, `medium`, `high`, `xhigh` or `max`; `medium`
  /// when left out), [detail] (`brief`, `standard` or `detailed`) and [stop]
  /// shape the answer.
  /// [container] (skills) is sent as you write it; an answer that made a file
  /// lists it in `files`, and [downloadFile] reads it by its `id`.
  /// [model] is `pro-ultra`, the same as leaving it out, or `pro-ultra-max`, the
  /// stronger model, which costs more and always thinks.
  /// [thinking] with `{'type': 'disabled'}` answers without thinking
  /// first; it goes with [effort] `high` or lower.
  /// [idempotencyKey] is your own key for this request: a repeat of the same key
  /// and question within 6 hours gives back the first answer, free.
  Future<Map<String, dynamic>> ask(
    String question, {
    required BirthDetails birthDetails,
    String? language,
    String? conversationId,
    String? system,
    String? speed,
    List<String>? images,
    String? systemPrompt,
    String? promptSystem,
    String? responseFormat,
    Map<String, dynamic>? responseSchema,
    bool? thinkingSummary,
    Map<String, dynamic>? vastuContext,
    bool? webSearch,
    String? memoryUserId,
    List<VedikaFile>? attachments,
    List<String>? show,
    List<VedikaTool>? tools,
    String? toolTurnId,
    List<VedikaToolResult>? toolResults,
    Map<String, dynamic>? toolChoice,
    int? maxTokens,
    String? effort,
    String? model,
    Map<String, dynamic>? thinking,
    String? detail,
    List<String>? stop,
    Object? container,
    String? idempotencyKey,
  }) =>
      _client.post(
          '/api/v1/astrology/query',
          _body(
            question,
            birthDetails: birthDetails,
            language: language,
            conversationId: conversationId,
            system: system,
            speed: speed,
            images: images,
            systemPrompt: systemPrompt,
            promptSystem: promptSystem,
            responseFormat: responseFormat,
            responseSchema: responseSchema,
            thinkingSummary: thinkingSummary,
            vastuContext: vastuContext,
            webSearch: webSearch,
            memoryUserId: memoryUserId,
            attachments: attachments,
            show: show,
            tools: tools,
            toolTurnId: toolTurnId,
            toolResults: toolResults,
            toolChoice: toolChoice,
            maxTokens: maxTokens,
            effort: effort,
            model: model,
            thinking: thinking,
            detail: detail,
            stop: stop,
            container: container,
          ),
          idempotencyKey: idempotencyKey,
          timeout: const Duration(seconds: 120));

  /// Ask and read the answer as named events. Cancelling the subscription
  /// stops the request. On Flutter web the events arrive together at the end.
  /// The settings are those of [ask].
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
    String? systemPrompt,
    String? promptSystem,
    String? responseFormat,
    Map<String, dynamic>? responseSchema,
    bool? thinkingSummary,
    Map<String, dynamic>? vastuContext,
    bool? webSearch,
    String? memoryUserId,
    List<VedikaFile>? attachments,
    List<String>? show,
    List<VedikaTool>? tools,
    String? toolTurnId,
    List<VedikaToolResult>? toolResults,
    Map<String, dynamic>? toolChoice,
    int? maxTokens,
    String? effort,
    String? model,
    Map<String, dynamic>? thinking,
    String? detail,
    List<String>? stop,
    Object? container,
    String? idempotencyKey,
  }) =>
      _client.postEvents(
          '/api/v1/astrology/query/stream',
          _body(
            question,
            birthDetails: birthDetails,
            language: language,
            conversationId: conversationId,
            system: system,
            speed: speed,
            images: images,
            systemPrompt: systemPrompt,
            promptSystem: promptSystem,
            responseFormat: responseFormat,
            responseSchema: responseSchema,
            thinkingSummary: thinkingSummary,
            vastuContext: vastuContext,
            webSearch: webSearch,
            memoryUserId: memoryUserId,
            attachments: attachments,
            show: show,
            tools: tools,
            toolTurnId: toolTurnId,
            toolResults: toolResults,
            toolChoice: toolChoice,
            maxTokens: maxTokens,
            effort: effort,
            model: model,
            thinking: thinking,
            detail: detail,
            stop: stop,
            container: container,
          ),
          idempotencyKey: idempotencyKey);

  /// Answer an `ask_user` question: the picked label(s), or the user's own
  /// words, sent as the next turn of [conversationId]. Pass the settings the
  /// first question had.
  Stream<VedikaStreamEvent> replyToAskUser(
    List<String> picks, {
    required String conversationId,
    required BirthDetails birthDetails,
    String? language,
    String? system,
    String? speed,
    String? systemPrompt,
    String? promptSystem,
    String? responseFormat,
    Map<String, dynamic>? responseSchema,
    bool? thinkingSummary,
    Map<String, dynamic>? vastuContext,
    bool? webSearch,
    String? memoryUserId,
    List<String>? show,
    List<VedikaTool>? tools,
    Map<String, dynamic>? toolChoice,
    int? maxTokens,
    String? effort,
    String? model,
    Map<String, dynamic>? thinking,
    String? detail,
    List<String>? stop,
    Object? container,
    String? idempotencyKey,
  }) =>
      stream(askUserReplyText(picks),
          birthDetails: birthDetails,
          conversationId: conversationId,
          language: language,
          system: system,
          speed: speed,
          systemPrompt: systemPrompt,
          promptSystem: promptSystem,
          responseFormat: responseFormat,
          responseSchema: responseSchema,
          thinkingSummary: thinkingSummary,
          vastuContext: vastuContext,
          webSearch: webSearch,
          memoryUserId: memoryUserId,
          show: show,
          tools: tools,
          toolChoice: toolChoice,
          maxTokens: maxTokens,
          effort: effort,
          model: model,
          thinking: thinking,
          detail: detail,
          stop: stop,
          container: container,
          idempotencyKey: idempotencyKey);

  /// The bytes of a file an answer made, by its [VedikaAnswerFile.id].
  Future<Uint8List> downloadFile(String fileId) =>
      _client.getBytes('/v1/files/${_segment(fileId, 'fileId')}/content');

  /// What is saved for one of your end users, by the `memoryUserId` you send
  /// with their questions: `memoryUserId`, `text` and `updatedAt`. When nothing
  /// is saved, the error's `code` is `MEMORY_NOT_FOUND`. It is free.
  Future<Map<String, dynamic>> getMemory(String memoryUserId) =>
      _client.get('/api/v1/memory/${_segment(memoryUserId, 'memoryUserId')}');

  /// Replace what is saved for one of your end users. Memory across chats must
  /// be on for the key (dashboard, AI defaults). It is free.
  Future<Map<String, dynamic>> replaceMemory(
          String memoryUserId, String text) =>
      _client.put('/api/v1/memory/${_segment(memoryUserId, 'memoryUserId')}',
          {'text': text});

  /// Delete what is saved for one of your end users. `deleted` says whether
  /// there was anything. It is free, and works with memory off too.
  Future<Map<String, dynamic>> deleteMemory(String memoryUserId) => _client
      .delete('/api/v1/memory/${_segment(memoryUserId, 'memoryUserId')}');

  /// Delete one conversation.
  Future<Map<String, dynamic>> deleteConversation(String conversationId) =>
      _client.delete(
          '/api/v1/conversations/${_segment(conversationId, 'conversationId')}');

  /// [id] as one escaped path segment.
  static String _segment(String id, String name) {
    if (id.trim().isEmpty || id == '.' || id == '..') {
      throw ArgumentError.value(id, name, 'is empty or not an id');
    }
    return Uri.encodeComponent(id);
  }
}
