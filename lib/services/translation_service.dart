import 'dart:convert';

import 'package:http/http.dart' as http;

class TranslationResult {
  const TranslationResult({required this.text, required this.sourceLanguage});

  final String text;
  final String sourceLanguage;
}

class TranslationService {
  TranslationService._();

  static final TranslationService instance = TranslationService._();

  static const _fullTagTargets = {'zh-CN', 'zh-TW'};
  static const minLength = 12;

  final _cache = <String, Future<TranslationResult?>>{};

  static String toGoogleLanguage(String language) =>
      _fullTagTargets.contains(language)
      ? language
      : language.split('-').first.toLowerCase();

  static bool isSameLanguage(String source, String target) =>
      source.split('-').first.toLowerCase() ==
      target.split('-').first.toLowerCase();

  Future<TranslationResult?> translate(String text, String targetLanguage) {
    final trimmed = text.trim();
    if (trimmed.length < minLength) return Future.value(null);
    final key = '$targetLanguage\u0000$trimmed';
    return _cache.putIfAbsent(key, () async {
      try {
        return await _request(trimmed, targetLanguage);
      } catch (_) {
        _cache.remove(key);
        return null;
      }
    });
  }

  Future<TranslationResult?> _request(
    String text,
    String targetLanguage,
  ) async {
    final uri = Uri.https('translate.googleapis.com', '/translate_a/single', {
      'client': 'gtx',
      'sl': 'auto',
      'tl': toGoogleLanguage(targetLanguage),
      'dt': 't',
    });
    final response = await http.post(uri, body: {'q': text});
    if (response.statusCode != 200) return null;
    final data = jsonDecode(utf8.decode(response.bodyBytes)) as List<dynamic>;
    final segments = (data.first as List<dynamic>?) ?? const [];
    final translated = segments
        .map((segment) => (segment as List<dynamic>).first as String? ?? '')
        .join();
    final source = data.length > 2 ? (data[2] as String? ?? '') : '';
    if (source.isEmpty || isSameLanguage(source, targetLanguage)) return null;
    if (translated.trim() == text) return null;
    return TranslationResult(text: translated, sourceLanguage: source);
  }
}
