import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'claude_transport.dart';

/// Which API a model list belongs to.
enum ModelVendor { gemini, claude }

/// A model the Owner can pick in Settings.
class CatalogModel {
  const CatalogModel({required this.id, this.displayName, this.usable});

  /// Exact name sent to the API, e.g. `gemini-3.6-flash`.
  final String id;
  final String? displayName;

  /// Result of the last "Thử" call with the Owner's key: true works,
  /// false failed, null not tried yet.
  final bool? usable;

  String get label => displayName == null || displayName == id
      ? id
      : '$displayName ($id)';

  CatalogModel withUsable(bool? value) =>
      CatalogModel(id: id, displayName: displayName, usable: value);

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'name': ?displayName,
    'usable': ?usable,
  };

  static CatalogModel? fromJson(Object? raw) {
    if (raw is! Map || raw['id'] is! String) return null;
    return CatalogModel(
      id: raw['id'] as String,
      displayName: raw['name'] as String?,
      usable: raw['usable'] as bool?,
    );
  }
}

/// Outcome of fetching a list or trying one model.
class CatalogResult<T> {
  const CatalogResult.ok(T this.value) : error = null;
  const CatalogResult.failed(String this.error) : value = null;

  final T? value;
  final String? error;
  bool get ok => error == null;
}

/// Fetches the models the Owner's key can call, keeps the last list on the
/// phone, and records which models answered a short test call.
///
/// Google's list does not say which models are in the free tier, so
/// [tryModel] is how the Owner finds out with their own key.
class ModelCatalog {
  ModelCatalog({http.Client? httpClient, this.timeout = const Duration(seconds: 15)})
    : _httpClient = httpClient ?? http.Client();

  final http.Client _httpClient;
  final Duration timeout;

  static const int _maxPages = 5;

  static String _storeKey(ModelVendor vendor) => 'ai_model_catalog_${vendor.name}';

  /// The list saved by the last successful fetch, empty if never fetched.
  static Future<List<CatalogModel>> saved(ModelVendor vendor) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final raw = prefs.getString(_storeKey(vendor));
      if (raw == null) return const <CatalogModel>[];
      final decoded = jsonDecode(raw);
      final models = decoded is Map ? decoded['models'] : null;
      if (models is! List) return const <CatalogModel>[];
      return models
          .map(CatalogModel.fromJson)
          .whereType<CatalogModel>()
          .toList(growable: false);
    } catch (_) {
      return const <CatalogModel>[];
    }
  }

  static Future<void> _save(ModelVendor vendor, List<CatalogModel> models) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _storeKey(vendor),
      jsonEncode(<String, dynamic>{
        'fetchedAt': DateTime.now().millisecondsSinceEpoch,
        'models': models.map((m) => m.toJson()).toList(),
      }),
    );
  }

  /// Fetches the list from the API and saves it, keeping earlier test marks.
  Future<CatalogResult<List<CatalogModel>>> refresh(
    ModelVendor vendor,
    String apiKey,
  ) async {
    try {
      final fetched = vendor == ModelVendor.gemini
          ? await _fetchGemini(apiKey)
          : await _fetchClaude(apiKey);
      if (!fetched.ok) return fetched;
      final marks = <String, bool?>{
        for (final model in await saved(vendor)) model.id: model.usable,
      };
      final merged = fetched.value!
          .map((model) => model.withUsable(marks[model.id]))
          .toList(growable: false);
      await _save(vendor, merged);
      return CatalogResult.ok(merged);
    } on TimeoutException {
      return const CatalogResult.failed('Quá thời gian chờ khi lấy danh sách.');
    } catch (e) {
      return CatalogResult.failed('$e');
    }
  }

  Future<CatalogResult<List<CatalogModel>>> _fetchGemini(String apiKey) async {
    final models = <CatalogModel>[];
    String? pageToken;
    for (var page = 0; page < _maxPages; page++) {
      final response = await _httpClient
          .get(
            Uri.https('generativelanguage.googleapis.com', '/v1beta/models', {
              'pageSize': '1000',
              'pageToken': ?pageToken,
            }),
            headers: <String, String>{'x-goog-api-key': apiKey},
          )
          .timeout(timeout);
      if (response.statusCode != 200) {
        return CatalogResult.failed('HTTP ${response.statusCode}');
      }
      final decoded = jsonDecode(utf8.decode(response.bodyBytes)) as Map;
      for (final raw in (decoded['models'] as List? ?? const [])) {
        if (raw is! Map || raw['name'] is! String) continue;
        final id = (raw['name'] as String).replaceFirst('models/', '');
        final methods = (raw['supportedGenerationMethods'] as List? ?? const [])
            .whereType<String>();
        if (!methods.contains('generateContent') || !isChatGemini(id)) continue;
        models.add(
          CatalogModel(id: id, displayName: raw['displayName'] as String?),
        );
      }
      pageToken = decoded['nextPageToken'] as String?;
      if (pageToken == null || pageToken.isEmpty) break;
    }
    models.sort((a, b) => a.id.compareTo(b.id));
    return CatalogResult.ok(models);
  }

  /// Keeps chat models; drops speech, image, embedding and live variants that
  /// also expose `generateContent` but cannot answer Z's chat.
  static bool isChatGemini(String id) {
    if (!id.startsWith('gemini')) return false;
    const skip = <String>['tts', 'embedding', 'image', 'audio', 'live'];
    return !skip.any(id.contains);
  }

  Future<CatalogResult<List<CatalogModel>>> _fetchClaude(String apiKey) async {
    final models = <CatalogModel>[];
    String? afterId;
    for (var page = 0; page < _maxPages; page++) {
      final response = await _httpClient
          .get(
            Uri.https('api.anthropic.com', '/v1/models', {
              'limit': '100',
              'after_id': ?afterId,
            }),
            headers: <String, String>{
              'x-api-key': apiKey,
              'anthropic-version': ClaudeTransport.apiVersion,
            },
          )
          .timeout(timeout);
      if (response.statusCode != 200) {
        return CatalogResult.failed('HTTP ${response.statusCode}');
      }
      final decoded = jsonDecode(utf8.decode(response.bodyBytes)) as Map;
      for (final raw in (decoded['data'] as List? ?? const [])) {
        if (raw is! Map || raw['id'] is! String) continue;
        models.add(
          CatalogModel(
            id: raw['id'] as String,
            displayName: raw['display_name'] as String?,
          ),
        );
      }
      if (decoded['has_more'] != true) break;
      afterId = decoded['last_id'] as String?;
      if (afterId == null) break;
    }
    return CatalogResult.ok(models);
  }

  /// Sends one very short request with the Owner's key and saves the result
  /// on the model's row. A 429 or 403 marks the model as not usable for now.
  Future<CatalogResult<bool>> tryModel(
    ModelVendor vendor,
    String apiKey,
    String modelId,
  ) async {
    try {
      final http.Response response;
      if (vendor == ModelVendor.gemini) {
        response = await _httpClient
            .post(
              Uri.https(
                'generativelanguage.googleapis.com',
                '/v1beta/models/$modelId:generateContent',
              ),
              headers: <String, String>{
                'Content-Type': 'application/json; charset=utf-8',
                'x-goog-api-key': apiKey,
              },
              body: jsonEncode(<String, dynamic>{
                'contents': [
                  {
                    'role': 'user',
                    'parts': [
                      {'text': 'ping'},
                    ],
                  },
                ],
                'generationConfig': {'maxOutputTokens': 8},
              }),
            )
            .timeout(timeout);
      } else {
        response = await _httpClient
            .post(
              Uri.https('api.anthropic.com', '/v1/messages'),
              headers: <String, String>{
                'content-type': 'application/json; charset=utf-8',
                'x-api-key': apiKey,
                'anthropic-version': ClaudeTransport.apiVersion,
              },
              body: jsonEncode(<String, dynamic>{
                'model': modelId,
                'max_tokens': 16,
                'messages': [
                  {'role': 'user', 'content': 'ping'},
                ],
              }),
            )
            .timeout(timeout);
      }
      final usable = response.statusCode == 200;
      await _mark(vendor, modelId, usable);
      return CatalogResult.ok(usable);
    } on TimeoutException {
      return const CatalogResult.failed('Quá thời gian chờ khi thử model.');
    } catch (e) {
      return CatalogResult.failed('$e');
    }
  }

  static Future<void> _mark(ModelVendor vendor, String modelId, bool usable) async {
    final models = await saved(vendor);
    if (!models.any((m) => m.id == modelId)) return;
    await _save(vendor, [
      for (final model in models)
        model.id == modelId ? model.withUsable(usable) : model,
    ]);
  }

  /// True when [modelId] can be sent: either no list was fetched yet, or the
  /// saved list contains it.
  static Future<bool> accepts(ModelVendor vendor, String modelId) async {
    final models = await saved(vendor);
    return models.isEmpty || models.any((m) => m.id == modelId);
  }

  void dispose() => _httpClient.close();
}
