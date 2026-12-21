import 'dart:async';
import 'dart:convert';

import '../exceptions.dart';

/// One option of an [AskQuestion].
class AskOption {
  /// Also the text to send back when picked.
  final String label;
  final String? description;
  final bool recommended;
  final String? preview;

  const AskOption(this.label,
      {this.description, this.recommended = false, this.preview});

  static AskOption? _parse(Object? json) {
    if (json is! Map || json['label'] is! String) return null;
    final description = json['description'];
    final preview = json['preview'];
    return AskOption(
      json['label'] as String,
      description: description is String ? description : null,
      recommended: json['recommended'] == true,
      preview: preview is String ? preview : null,
    );
  }
}

/// One question the model asks the user.
class AskQuestion {
  final String id;

  /// Short chip label.
  final String header;
  final String question;
  final bool multiSelect;
  final List<AskOption> options;

  const AskQuestion({
    required this.id,
    required this.header,
    required this.question,
    required this.multiSelect,
    required this.options,
  });

  static AskQuestion? _parse(Object? json) {
    if (json is! Map || json['options'] is! List) return null;
    return AskQuestion(
      id: '${json['id'] ?? ''}',
      header: '${json['header'] ?? ''}',
      question: '${json['question'] ?? ''}',
      multiSelect: json['multi_select'] == true,
      options: [
        for (final option in json['options'] as List)
          if (AskOption._parse(option) != null) AskOption._parse(option)!,
      ],
    );
  }
}

/// The model's question to the user. Show it, then send the pick as the next
/// question on the same conversation (see `query.replyToAskUser`).
class AskUser {
  final String callId;
  final List<AskQuestion> questions;

  const AskUser(this.callId, this.questions);

  static AskUser? parse(Object? json) {
    if (json is! Map || json['questions'] is! List) return null;
    final questions = <AskQuestion>[];
    for (final item in json['questions'] as List) {
      final question = AskQuestion._parse(item);
      if (question == null) return null;
      questions.add(question);
    }
    return AskUser('${json['call_id'] ?? ''}', questions);
  }
}

/// One named frame of the answer stream.
class VedikaStreamEvent {
  /// `started`, `stage_completed`, `progress`, `clause`, `ask_user`,
  /// `completed`, `billing_completed`, `billing_error`, `data_sources`,
  /// `error`, or `unknown`. A new frame name is `unknown`, never an error.
  final String type;

  /// The frame name as the server sent it.
  final String name;

  /// The decoded JSON, or the raw text when it is not JSON.
  final Object? data;

  /// What to print for this event, or null when there is nothing: the next piece
  /// of the answer with the space or line break in front of it, or the whole
  /// answer when it came in one piece. Printing the [text] of every event prints
  /// the answer.
  final String? text;

  const VedikaStreamEvent(this.type, this.name, this.data, {this.text});

  static const _known = {
    'started',
    'stage_completed',
    'progress',
    'clause',
    'ask_user',
    'completed',
    'billing_completed',
    'billing_error',
    'data_sources',
    'error',
  };

  /// [answering] says that a piece of the answer came before this frame.
  factory VedikaStreamEvent.parse(String name, String raw,
      {bool answering = false}) {
    Object? data;
    try {
      data = jsonDecode(raw);
    } on FormatException {
      return VedikaStreamEvent('unknown', name, raw);
    }
    final known = _known.contains(name) &&
        (name != 'ask_user' || AskUser.parse(data) != null);
    return VedikaStreamEvent(known ? name : 'unknown', name, data,
        text: _textOf(name, data, answering));
  }

  static String? _textOf(String name, Object? data, bool answering) =>
      switch ((name, data)) {
        // The API names the separator only when it is not one space.
        ('clause', {'text': final String text, 'gap': final String gap}) =>
          gap + text,
        ('clause', {'text': final String text}) =>
          answering ? ' $text' : text,
        // A short answer comes whole, with no clause before it.
        ('completed', {'response': final String response}) when !answering =>
          response,
        _ => null,
      };

  /// The question of an `ask_user` frame.
  AskUser? get askUser => type == 'ask_user' ? AskUser.parse(data) : null;
}

/// What a finished stream amounts to.
class VedikaAnswer {
  final String answer;

  /// Pass this back to continue the conversation.
  final String? conversationId;

  /// Set when the model asked the user a question instead of finishing.
  final AskUser? askUser;

  /// The whole `completed` frame.
  final Map<String, dynamic> completed;
  final Map<String, dynamic>? billing;

  const VedikaAnswer({
    required this.answer,
    required this.completed,
    this.conversationId,
    this.askUser,
    this.billing,
  });
}

/// The text to send back for an ask: the picked labels, or the user's own words.
String askUserReplyText(List<String> picks) {
  final labels = [
    for (final pick in picks)
      if (pick.trim().isNotEmpty) pick.trim()
  ];
  if (labels.isEmpty) {
    throw ArgumentError.value(picks, 'picks', 'pick at least one option label');
  }
  return labels.join(', ');
}

/// Reading a whole answer stream.
extension VedikaAnswerStream on Stream<VedikaStreamEvent> {
  /// Reads to the end and returns the answer. Throws [VedikaApiError] on an
  /// `error` frame and [VedikaStreamCutError] when the stream ends before
  /// `completed`.
  Future<VedikaAnswer> finalAnswer(
      {void Function(VedikaStreamEvent event)? onEvent}) async {
    final clauses = StringBuffer();
    Map<String, dynamic>? completed;
    Map<String, dynamic>? billing;
    AskUser? ask;
    try {
      await for (final event in this) {
        onEvent?.call(event);
        final data = event.data;
        final map = data is Map<String, dynamic> ? data : null;
        switch (event.type) {
          case 'clause':
            clauses.write(event.text ?? '');
          case 'ask_user':
            ask = event.askUser;
          case 'billing_completed':
            billing = map;
          case 'completed':
            completed = map;
          case 'error':
            final status = map?['statusCode'] ?? map?['status'];
            throw VedikaApiError(
              '${map?['message'] ?? map?['error'] ?? 'The stream ended with an error'}',
              statusCode: status is int ? status : null,
              body: map,
            );
        }
      }
    } on VedikaStreamCutError catch (cut) {
      throw VedikaStreamCutError(cut.message,
          partialAnswer: clauses.toString());
    }
    if (completed == null) {
      throw VedikaStreamCutError('The stream ended before the answer was complete.',
          partialAnswer: clauses.toString());
    }
    final response = completed['response'];
    final conversation = completed['conversationId'];
    return VedikaAnswer(
      answer: response is String ? response : clauses.toString(),
      conversationId: conversation is String ? conversation : null,
      askUser: ask,
      completed: completed,
      billing: billing,
    );
  }
}
