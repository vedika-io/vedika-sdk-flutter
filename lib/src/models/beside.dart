// What a question can carry beside its words, and what an answer can.
import 'dart:convert';

/// A file to read with a question, such as an old reading.
class VedikaFile {
  /// Its name, such as `reading-2024.pdf`.
  final String? title;

  /// `application/pdf`, `text/plain`, `text/csv`, `text/markdown` or
  /// `application/json`.
  final String mediaType;

  /// What the file holds. A text file is UTF-8. Empty for a link.
  final List<int> data;

  /// The `https` link of a PDF sent by link.
  final String? url;

  const VedikaFile({required this.mediaType, required this.data, this.title})
      : url = null;

  /// A PDF by its `https` link.
  const VedikaFile.link(String this.url, {this.title})
      : mediaType = _pdf,
        data = const [];

  static const _pdf = 'application/pdf';

  /// Throws [ArgumentError] for a file that cannot be sent.
  void check() {
    if (url != null) return;
    if (mediaType.isEmpty) {
      throw ArgumentError.value(title, 'attachments',
          'a file needs its mediaType, such as application/pdf');
    }
    if (data.isEmpty) {
      throw ArgumentError.value(title, 'attachments', 'the file is empty');
    }
    if (mediaType == _pdf) return;
    try {
      utf8.decode(data);
    } on FormatException {
      throw ArgumentError.value(
          title, 'attachments', 'a text file must be UTF-8');
    }
  }

  /// The file as the API takes it: a PDF as base64 or as its link, a text
  /// file as its text.
  Map<String, dynamic> toJson() {
    final pdf = mediaType == _pdf;
    return {
      'type': 'document',
      if (title != null && title!.isNotEmpty) 'title': title,
      'source': url != null
          ? {'type': 'url', 'url': url}
          : {
              'type': pdf ? 'base64' : 'text',
              'media_type': mediaType,
              'data': pdf ? base64Encode(data) : utf8.decode(data),
            },
    };
  }
}

/// One of your own tools. The model calls it when the answer needs it: see
/// `VedikaAnswer.toolCalls`.
class VedikaTool {
  final String name;
  final String description;

  /// Any JSON Schema the model API takes.
  final Map<String, dynamic> inputSchema;

  /// Set for a tool type of the model API, such as one that starts with `bash_`.
  final String? type;

  /// Other keys the model API takes, such as `strict` or `cache_control`.
  final Map<String, dynamic> extra;

  const VedikaTool(
      {required this.name,
      required this.description,
      required this.inputSchema,
      this.extra = const {}})
      : type = null;

  /// One of the model API's own tool types that your app runs: its type starts
  /// with `bash_`, `text_editor_`, `computer_`, `browser_`, `memory_` or `wait_`.
  /// A toolset such as `computer_toolset_20260801` takes no name. Such a tool takes no
  /// description or schema; [extra] holds its own keys, such as
  /// `display_width_px`.
  const VedikaTool.typed(
      {required String this.type, this.name = '', this.extra = const {}})
      : description = '',
        inputSchema = const {};

  Map<String, dynamic> toJson() => {
        if (type != null) 'type': type,
        if (name.isNotEmpty) 'name': name,
        if (type == null) 'description': description,
        if (type == null) 'inputSchema': inputSchema,
        ...extra,
      };
}

/// What one of your tools gave.
class VedikaToolResult {
  /// The [VedikaToolCall.id].
  final String toolUseId;

  /// Text or any JSON value.
  final Object? content;
  final bool isError;

  const VedikaToolResult(
      {required this.toolUseId, required this.content, this.isError = false});

  Map<String, dynamic> toJson() => {
        'toolUseId': toolUseId,
        'content': content,
        if (isError) 'isError': true,
      };
}

String _text(Object? value) => value is String ? value : '';

/// One call of a tool. [input] matches the tool's schema.
class VedikaToolCall {
  final String id;
  final String name;
  final Object? input;

  /// The toolset the call belongs to, such as `computer`; null for every other
  /// tool.
  final String? toolsetName;

  const VedikaToolCall(this.id, this.name, this.input, [this.toolsetName]);
}

/// A turn that waits for your tools. Run each call, then send the same question
/// again with [turnId] as `toolTurnId` and one [VedikaToolResult] for each
/// call. A turn waits 24 hours, 7 days with an Enterprise key.
class VedikaToolCalls {
  final String turnId;
  final List<VedikaToolCall> calls;

  const VedikaToolCalls(this.turnId, this.calls);

  /// Reads the `toolTurnId` and `toolUses` of an answer or of a `tool_use`
  /// event. Null when there is no call.
  static VedikaToolCalls? parse(Object? json) {
    if (json is! Map || json['toolUses'] is! List) return null;
    final calls = [
      for (final use in json['toolUses'] as List)
        if (use is Map && use['id'] is String && use['name'] is String)
          VedikaToolCall(
              use['id'] as String,
              use['name'] as String,
              use['input'],
              use['toolsetName'] is String
                  ? use['toolsetName'] as String
                  : null),
    ];
    if (calls.isEmpty) return null;
    return VedikaToolCalls(_text(json['toolTurnId']), calls);
  }
}

/// A picture the turn drew: a birth, transit or dasha chart, or a planet or a
/// sign.
class VedikaChart {
  /// `natal`, `transit`, `dasha` or `art`.
  final String type;
  final String title;

  /// The picture in words.
  final String alt;
  final String mimeType;
  final String dataUrl;

  const VedikaChart(
      {required this.type,
      required this.title,
      required this.alt,
      required this.mimeType,
      required this.dataUrl});

  static VedikaChart? parse(Object? json) {
    if (json is! Map || json['dataUrl'] is! String) return null;
    return VedikaChart(
      type: _text(json['type']),
      title: _text(json['title']),
      alt: _text(json['alt']),
      mimeType: _text(json['mimeType']),
      dataUrl: json['dataUrl'] as String,
    );
  }
}

/// The result of one calculation, to draw beside the answer.
class VedikaCard {
  final String tool;
  final Object? data;

  const VedikaCard(this.tool, this.data);

  static VedikaCard? parse(Object? json) {
    if (json is! Map || json['tool'] is! String) return null;
    return VedikaCard(json['tool'] as String, json['data']);
  }
}

/// A finished file the model wrote with code: a CSV, or a Word, Excel,
/// PowerPoint or PDF file when `container` names that skill. Get its bytes with
/// `query.downloadFile(file.id)`. It is stored until you delete it.
class VedikaAnswerFile {
  /// Always `file`.
  final String format;

  /// For `query.downloadFile`.
  final String id;

  /// The file's name.
  final String title;
  final String? mimeType;
  final int? sizeBytes;

  const VedikaAnswerFile(this.id, this.title,
      {this.format = 'file', this.mimeType, this.sizeBytes});

  static VedikaAnswerFile? parse(Object? json) {
    if (json is! Map || json['id'] is! String) return null;
    final format = json['format'];
    final mimeType = json['mimeType'];
    final sizeBytes = json['sizeBytes'];
    return VedikaAnswerFile(
      json['id'] as String,
      _text(json['title']),
      format: format is String ? format : 'file',
      mimeType: mimeType is String ? mimeType : null,
      sizeBytes: sizeBytes is num ? sizeBytes.toInt() : null,
    );
  }
}

/// A page the answer used or a search returned.
class VedikaWebSource {
  final String url;
  final String title;

  /// When the page was last updated, when the search knows.
  final String? pageAge;

  const VedikaWebSource(this.url, this.title, {this.pageAge});

  static List<VedikaWebSource> _list(Object? json) => [
        if (json is List)
          for (final page in json)
            if (page is Map && page['url'] is String)
              VedikaWebSource(
                page['url'] as String,
                _text(page['title']),
                pageAge: page['pageAge'] is String
                    ? page['pageAge'] as String
                    : null,
              ),
      ];
}

/// What a web search found and cost. Show the sources with the answer.
class VedikaWebSearch {
  final int searches;
  final int pagesRead;
  final double priceUsd;
  final List<VedikaWebSource> sources;

  /// Every page the searches returned, whether or not the answer used it.
  final List<VedikaWebSource> results;

  const VedikaWebSearch(
      {required this.searches,
      required this.pagesRead,
      required this.priceUsd,
      required this.sources,
      this.results = const []});

  static VedikaWebSearch? parse(Object? json) {
    if (json is! Map) return null;
    final searches = json['searches'];
    final pages = json['pagesRead'];
    final price = json['priceUsd'];
    return VedikaWebSearch(
      searches: searches is num ? searches.toInt() : 0,
      pagesRead: pages is num ? pages.toInt() : 0,
      priceUsd: price is num ? price.toDouble() : 0.0,
      sources: VedikaWebSource._list(json['sources']),
      results: VedikaWebSource._list(json['results']),
    );
  }
}
