import '../client.dart';

/// Palmistry endpoints under `/v2/palmistry/`.
///
/// Palm references, AI readings and follow-up questions.
class PalmistryService {
  final VedikaClient _client;
  PalmistryService(this._client);

  /// Major palm lines reference.
  Future<Map<String, dynamic>> lines() =>
      _client.get('/v2/palmistry/lines');

  /// Palm mounts reference.
  Future<Map<String, dynamic>> mounts() =>
      _client.get('/v2/palmistry/mounts');

  /// Finger types reference.
  Future<Map<String, dynamic>> fingers() =>
      _client.get('/v2/palmistry/fingers');

  /// Hand shapes reference.
  Future<Map<String, dynamic>> shapes() =>
      _client.get('/v2/palmistry/shapes');

  /// Ask a follow-up question about a stored palm reading.
  ///
  /// [readingId] comes from a palm reading. When [language] is omitted, the
  /// API detects it from [question]. Earlier [history] messages are sent in
  /// their original order. Reuse [idempotencyKey] when retrying one question.
  Future<Map<String, dynamic>> ask(
    String readingId,
    String question, {
    String? language,
    List<Map<String, String>>? history,
    String? idempotencyKey,
  }) =>
      _client.post('/v2/palmistry/ask', {
        'readingId': readingId,
        'question': question,
        if (language != null) 'language': language,
        if (history != null) 'history': history,
      }, idempotencyKey: idempotencyKey);

  /// Read one palm photo, or both hands from two photos.
  ///
  /// Send [image] (with [hand]) or [images], never both. A photo is base64 (see
  /// `QueryService.encodeImage`) or a data URI: JPEG, PNG, WebP or GIF, up to
  /// 5 MB. The photo is not stored; ask the person for permission first. A
  /// photo that is not a palm or is too unclear throws and is not charged.
  ///
  /// [depth] `deep` is a closer, longer reading at its own price; it can take up
  /// to 110 seconds. With it, [question] is what the person wants to know, and
  /// the reading answers it in `data.answer`. With [birthDetails] (`datetime`,
  /// `latitude`, `longitude` and, if you have it, `timezone`) the answer uses the
  /// person's birth chart beside the palm.
  Future<Map<String, dynamic>> aiReading({
    String? image,
    String? hand,
    List<PalmPhoto>? images,
    String? dominantHand,
    String? language,
    bool? overlay,
    String? depth,
    String? question,
    Map<String, dynamic>? birthDetails,
  }) {
    final many = images != null && images.isNotEmpty;
    if ((image != null && image.isNotEmpty) == many) {
      throw ArgumentError('send either image or images, not both and not neither');
    }
    if (many && images.length > 2) {
      throw ArgumentError.value(images.length, 'images', 'send one or two photos');
    }
    return _client.post(
        '/v2/palmistry/ai-reading',
        {
          if (!many) 'image': image,
          if (!many && hand != null) 'hand': hand,
          if (many) 'images': [for (final photo in images) photo.toJson()],
          if (dominantHand != null) 'dominantHand': dominantHand,
          if (language != null) 'language': language,
          if (overlay != null) 'overlay': overlay,
          if (depth != null) 'depth': depth,
          if (question != null) 'question': question,
          if (birthDetails != null) 'birthDetails': birthDetails,
        },
        timeout: const Duration(seconds: 180));
  }
}

/// One photo of a two-hand palm reading.
class PalmPhoto {
  /// Base64 or a data URI.
  final String image;

  /// `left` or `right`.
  final String hand;

  const PalmPhoto(this.image, this.hand);

  Map<String, dynamic> toJson() => {'image': image, 'hand': hand};
}
