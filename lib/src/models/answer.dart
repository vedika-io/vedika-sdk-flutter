import 'dart:async';
import 'dart:convert';

import '../exceptions.dart';
import 'beside.dart';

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
  /// `chart`, `card`, `web_search`, `tool_use`, `answer_limited`,
  /// `thinking_summary`, `completed`, `billing_completed`, `billing_error`,
  /// `data_sources`, `file`, `tool_use_delta`, `error`, or `unknown`. A new
  /// frame name is `unknown`, never an error. A `tool_use_delta` is a piece of
  /// your tool's input as it is written; run calls only from `tool_use`.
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
    'chart',
    'card',
    'web_search',
    'tool_use',
    'answer_limited',
    'thinking_summary',
    'completed',
    'billing_completed',
    'billing_error',
    'data_sources',
    'file',
    'tool_use_delta',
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

/// What an answer amounts to, streamed or not.
class VedikaAnswer {
  final String answer;

  /// Pass this back to continue the conversation.
  final String? conversationId;

  /// Set when the model asked the user a question instead of finishing.
  final AskUser? askUser;

  /// The whole `completed` frame of a stream, or the whole reply of `ask`.
  final Map<String, dynamic> completed;
  final Map<String, dynamic>? billing;

  /// Set when the model called your tools instead of finishing.
  final VedikaToolCalls? toolCalls;

  /// The pictures the turn drew, when the question set `show`.
  final List<VedikaChart> charts;

  /// The results the turn chose to show, when the question set `show`.
  final List<VedikaCard> cards;

  /// The finished files the model wrote with code; see `query.downloadFile`.
  final List<VedikaAnswerFile> files;

  /// What a web search found and cost.
  final VedikaWebSearch? webSearch;

  /// Set when the answer was written at a limit, such as `time` or `length`.
  final String? limitedReason;

  /// The note on how the model reasoned, when the question asked for it. Only
  /// a stream gives it.
  final String? thinkingSummary;

  const VedikaAnswer({
    required this.answer,
    required this.completed,
    this.conversationId,
    this.askUser,
    this.billing,
    this.toolCalls,
    this.charts = const [],
    this.cards = const [],
    this.files = const [],
    this.webSearch,
    this.limitedReason,
    this.thinkingSummary,
  });

  /// The reply of `query.ask`, with the same fields as a streamed answer. A
  /// part beside the words that cannot be read is left out; the words stay.
  factory VedikaAnswer.fromJson(Map<String, dynamic> reply) {
    final response = reply['response'];
    final conversation = reply['conversationId'];
    final billing = reply['billing'];
    final charts = reply['charts'];
    final cards = reply['cards'];
    final files = reply['files'];
    return VedikaAnswer(
      answer: response is String ? response : '',
      completed: reply,
      conversationId: conversation is String ? conversation : null,
      askUser: AskUser.parse(reply['askUser']),
      billing: billing is Map<String, dynamic> ? billing : null,
      toolCalls: VedikaToolCalls.parse(reply),
      charts: [
        if (charts is List)
          for (final chart in charts.map(VedikaChart.parse))
            if (chart != null) chart,
      ],
      cards: [
        if (cards is List)
          for (final card in cards.map(VedikaCard.parse))
            if (card != null) card,
      ],
      files: [
        if (files is List)
          for (final file in files.map(VedikaAnswerFile.parse))
            if (file != null) file,
      ],
      webSearch: VedikaWebSearch.parse(reply['webSearch']),
      limitedReason: _limitedReason(reply['answerLimited']),
    );
  }

  static String? _limitedReason(Object? json) {
    final reason = json is Map ? json['reason'] : null;
    return reason is String && reason.isNotEmpty ? reason : null;
  }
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
    VedikaToolCalls? calls;
    final charts = <VedikaChart>[];
    final cards = <VedikaCard>[];
    final files = <VedikaAnswerFile>[];
    VedikaWebSearch? web;
    String? limited;
    String? thinking;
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
          case 'tool_use':
            calls = VedikaToolCalls.parse(data) ?? calls;
          case 'chart':
            final chart = VedikaChart.parse(data);
            if (chart != null) charts.add(chart);
          case 'card':
            final card = VedikaCard.parse(data);
            if (card != null) cards.add(card);
          case 'file':
            final file = VedikaAnswerFile.parse(data);
            if (file != null) files.add(file);
          case 'web_search':
            web = VedikaWebSearch.parse(data) ?? web;
          case 'answer_limited':
            limited = VedikaAnswer._limitedReason(data) ?? limited;
          case 'thinking_summary':
            final note = map?['text'];
            if (note is String) thinking = note;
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
    // What an event carried wins over the same field of the `completed` frame.
    final done = VedikaAnswer.fromJson(completed);
    return VedikaAnswer(
      answer: completed['response'] is String ? done.answer : clauses.toString(),
      conversationId: done.conversationId,
      askUser: ask ?? done.askUser,
      completed: completed,
      billing: billing,
      toolCalls: calls ?? done.toolCalls,
      charts: charts.isNotEmpty ? charts : done.charts,
      cards: cards.isNotEmpty ? cards : done.cards,
      files: files.isNotEmpty ? files : done.files,
      webSearch: web ?? done.webSearch,
      limitedReason: limited ?? done.limitedReason,
      thinkingSummary: thinking,
    );
  }
}
