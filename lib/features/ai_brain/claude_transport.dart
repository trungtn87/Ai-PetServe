import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

/// One tool call proposed by Claude, in the same shape Gemini uses.
class ClaudeToolCall {
  const ClaudeToolCall({required this.name, required this.args});

  final String name;
  final Map<String, dynamic> args;
}

/// Result of one Claude Messages API call.
class ClaudeCallResult {
  const ClaudeCallResult({
    this.text,
    this.toolCalls = const <ClaudeToolCall>[],
    this.statusCode,
    this.errorCode,
    this.detail,
  });

  final String? text;
  final List<ClaudeToolCall> toolCalls;
  final int? statusCode;
  final String? errorCode;
  final String? detail;

  bool get isSuccess =>
      toolCalls.isNotEmpty || (text != null && text!.isNotEmpty);
}

/// Sends a Gemini-shaped request body to the Claude Messages API.
///
/// The provider builds one request for Gemini (`contents`,
/// `systemInstruction`, `tools.functionDeclarations`). This class translates
/// it, so prompts, memory and tool declarations stay defined in one place.
class ClaudeTransport {
  ClaudeTransport({
    required http.Client httpClient,
    this.timeout = const Duration(seconds: 30),
  }) : _httpClient = httpClient;

  static const String apiVersion = '2023-06-01';
  static const int maxTokens = 1024;

  final http.Client _httpClient;
  final Duration timeout;

  Future<ClaudeCallResult> send({
    required String model,
    required String apiKey,
    required Map<String, dynamic> geminiBody,
  }) async {
    final request = buildRequest(model: model, geminiBody: geminiBody);
    try {
      final response = await _httpClient
          .post(
            Uri.https('api.anthropic.com', '/v1/messages'),
            headers: <String, String>{
              'content-type': 'application/json; charset=utf-8',
              'x-api-key': apiKey,
              'anthropic-version': apiVersion,
            },
            body: jsonEncode(request),
          )
          .timeout(timeout);
      final raw = utf8.decode(response.bodyBytes, allowMalformed: true);
      if (response.statusCode == 200) return parseResponse(raw);
      return ClaudeCallResult(
        statusCode: response.statusCode,
        errorCode: 'CLAUDE_HTTP_${response.statusCode}',
        detail: _errorMessage(raw) ?? 'HTTP ${response.statusCode}',
      );
    } on TimeoutException {
      return ClaudeCallResult(
        errorCode: 'CLAUDE_TIMEOUT',
        detail: 'Quá thời gian chờ ${timeout.inSeconds} giây.',
      );
    } on SocketException catch (e) {
      return ClaudeCallResult(errorCode: 'NETWORK_ERROR', detail: e.message);
    } on http.ClientException catch (e) {
      return ClaudeCallResult(errorCode: 'NETWORK_ERROR', detail: e.message);
    } catch (e) {
      return ClaudeCallResult(errorCode: 'UNKNOWN_ERROR', detail: '$e');
    }
  }

  /// Translates a Gemini `generateContent` body into a Messages API body.
  static Map<String, dynamic> buildRequest({
    required String model,
    required Map<String, dynamic> geminiBody,
  }) {
    final messages = <Map<String, dynamic>>[];
    for (final turn in (geminiBody['contents'] as List? ?? const [])) {
      if (turn is! Map) continue;
      final role = turn['role'] == 'model' ? 'assistant' : 'user';
      final text = (turn['parts'] as List? ?? const [])
          .whereType<Map>()
          .map((part) => part['text'])
          .whereType<String>()
          .join('\n')
          .trim();
      if (text.isEmpty) continue;
      // The API expects the conversation to open with the user and to
      // alternate roles; merge neighbours instead of dropping context.
      if (messages.isEmpty && role == 'assistant') continue;
      if (messages.isNotEmpty && messages.last['role'] == role) {
        messages.last['content'] = '${messages.last['content']}\n\n$text';
      } else {
        messages.add(<String, dynamic>{'role': role, 'content': text});
      }
    }

    final request = <String, dynamic>{
      'model': model,
      'max_tokens': maxTokens,
      'messages': messages,
    };

    final system = (geminiBody['systemInstruction'] as Map?)?['parts'];
    if (system is List) {
      final text = system
          .whereType<Map>()
          .map((part) => part['text'])
          .whereType<String>()
          .join('\n')
          .trim();
      if (text.isNotEmpty) request['system'] = text;
    }

    final tools = <Map<String, dynamic>>[];
    for (final group in (geminiBody['tools'] as List? ?? const [])) {
      if (group is! Map) continue;
      for (final declaration
          in (group['functionDeclarations'] as List? ?? const [])) {
        if (declaration is! Map) continue;
        tools.add(<String, dynamic>{
          'name': declaration['name'],
          if (declaration['description'] != null)
            'description': declaration['description'],
          'input_schema': toJsonSchema(
            declaration['parameters'] ??
                const <String, dynamic>{'type': 'OBJECT'},
          ),
        });
      }
    }
    if (tools.isNotEmpty) request['tools'] = tools;
    return request;
  }

  /// Gemini writes schema types in upper case (`OBJECT`, `STRING`); JSON
  /// Schema, which Claude reads, uses lower case.
  static Object? toJsonSchema(Object? schema) {
    if (schema is Map) {
      return <String, dynamic>{
        for (final entry in schema.entries)
          entry.key as String: entry.key == 'type' && entry.value is String
              ? (entry.value as String).toLowerCase()
              : toJsonSchema(entry.value),
      };
    }
    if (schema is List) return schema.map(toJsonSchema).toList();
    return schema;
  }

  static ClaudeCallResult parseResponse(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        return const ClaudeCallResult(errorCode: 'EMPTY_RESPONSE');
      }
      if (decoded['stop_reason'] == 'refusal') {
        return const ClaudeCallResult(
          statusCode: 200,
          errorCode: 'CLAUDE_REFUSAL',
          detail: 'Claude từ chối trả lời câu này.',
        );
      }
      final buffer = StringBuffer();
      final calls = <ClaudeToolCall>[];
      for (final block in (decoded['content'] as List? ?? const [])) {
        if (block is! Map) continue;
        if (block['type'] == 'text' && block['text'] is String) {
          final chunk = (block['text'] as String).trim();
          if (chunk.isEmpty) continue;
          if (buffer.isNotEmpty) buffer.write('\n');
          buffer.write(chunk);
        } else if (block['type'] == 'tool_use' && block['name'] is String) {
          final input = block['input'];
          calls.add(
            ClaudeToolCall(
              name: block['name'] as String,
              args: input is Map
                  ? Map<String, dynamic>.from(input)
                  : const <String, dynamic>{},
            ),
          );
        }
      }
      final text = buffer.toString().trim();
      final result = ClaudeCallResult(
        text: text.isEmpty ? null : text,
        toolCalls: calls,
        statusCode: 200,
      );
      if (!result.isSuccess) {
        return const ClaudeCallResult(
          statusCode: 200,
          errorCode: 'EMPTY_RESPONSE',
          detail: 'Claude trả về 200 nhưng không có nội dung.',
        );
      }
      return result;
    } catch (_) {
      return const ClaudeCallResult(errorCode: 'EMPTY_RESPONSE');
    }
  }

  static String? _errorMessage(String raw) {
    try {
      final decoded = jsonDecode(raw);
      final error = decoded is Map ? decoded['error'] : null;
      if (error is Map && error['message'] is String) {
        return error['message'] as String;
      }
    } catch (_) {}
    return null;
  }
}
