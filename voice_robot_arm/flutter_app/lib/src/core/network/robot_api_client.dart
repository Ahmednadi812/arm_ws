import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:voice_robot_arm/src/core/config/backend_config.dart';
import 'package:voice_robot_arm/src/features/voice_control/domain/command_models.dart';

class RobotApiClient {
  final http.Client _httpClient;
  final Duration timeout;
  final Duration commandTimeout;

  RobotApiClient({
    http.Client? httpClient,
    this.timeout = BackendDefaults.requestTimeout,
    this.commandTimeout = BackendDefaults.commandExecutionTimeout,
  }) : _httpClient = httpClient ?? http.Client();

  Uri _buildUri(String baseUrl, String path) {
    final trimmed = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    return Uri.parse('$trimmed$path');
  }

  Map<String, String> _headers(String token) {
    final map = <String, String>{
      'Accept': 'application/json',
      'Content-Type': 'application/json',
    };
    if (token.trim().isNotEmpty) {
      map['Authorization'] = 'Bearer ${token.trim()}';
    }
    return map;
  }

  Future<BackendHealth> getHealth(String baseUrl) async {
    final json = await _sendJson(
      () => _httpClient.get(_buildUri(baseUrl, '/health'), headers: _headers('')),
    );
    return BackendHealth.fromJson(json);
  }

  Future<RobotStatus> getRobotStatus(BackendConnectionConfig config) async {
    final json = await _sendJson(
      () => _httpClient.get(
        _buildUri(config.baseUrl, '/robot/status'),
        headers: _headers(config.apiToken),
      ),
    );
    return RobotStatus.fromJson(json);
  }

  Future<CommandsOverview> getCommands(BackendConnectionConfig config) async {
    final json = await _sendJson(
      () => _httpClient.get(
        _buildUri(config.baseUrl, '/commands'),
        headers: _headers(config.apiToken),
      ),
    );
    return CommandsOverview.fromJson(json);
  }

  Future<InterpretResult> interpretTranscript({
    required BackendConnectionConfig config,
    required String transcript,
    required String language,
  }) async {
    final json = await _sendJson(
      () => _httpClient.post(
        _buildUri(config.baseUrl, '/command/interpret'),
        headers: _headers(config.apiToken),
        body: jsonEncode({
          'transcript': transcript,
          'language': language,
        }),
      ),
    );
    return InterpretResult.fromJson(json);
  }

  Future<ValidationResult> validateCommand({
    required BackendConnectionConfig config,
    required String command,
    required String language,
    required String source,
  }) async {
    final json = await _sendJson(
      () => _httpClient.post(
        _buildUri(config.baseUrl, '/command/validate'),
        headers: _headers(config.apiToken),
        body: jsonEncode({
          'command': command,
          'parameters': const <String, dynamic>{},
          'language': language,
          'source': source,
        }),
      ),
    );
    return ValidationResult.fromJson(json);
  }

  Future<CommandRecord> sendCommand({
    required BackendConnectionConfig config,
    required String command,
    required String language,
    required String source,
    required String requestId,
  }) async {
    final json = await _sendJson(
      () => _httpClient.post(
        _buildUri(config.baseUrl, '/command'),
        headers: _headers(config.apiToken),
        body: jsonEncode({
          'command': command,
          'parameters': const <String, dynamic>{},
          'language': language,
          'request_id': requestId,
          'source': source,
        }),
      ),
      requestTimeout: commandTimeout,
    );
    return CommandRecord.fromJson(json);
  }

  Future<StopResult> emergencyStop({
    required BackendConnectionConfig config,
    required String reason,
    required String requestId,
  }) async {
    final json = await _sendJson(
      () => _httpClient.post(
        _buildUri(config.baseUrl, '/stop'),
        headers: _headers(config.apiToken),
        body: jsonEncode({
          'reason': reason,
          'request_id': requestId,
        }),
      ),
    );
    return StopResult.fromJson(json);
  }

  Future<RobotStatus> clearEmergencyStop(BackendConnectionConfig config) async {
    final json = await _sendJson(
      () => _httpClient.post(
        _buildUri(config.baseUrl, '/robot/estop/reset'),
        headers: _headers(config.apiToken),
      ),
    );
    return RobotStatus.fromJson(json);
  }

  Future<RobotStatus> resetSimulator(BackendConnectionConfig config) async {
    final json = await _sendJson(
      () => _httpClient.post(
        _buildUri(config.baseUrl, '/simulator/reset'),
        headers: _headers(config.apiToken),
      ),
    );
    return RobotStatus.fromJson(json);
  }

  Future<Map<String, dynamic>> _sendJson(
    Future<http.Response> Function() request, {
    Duration? requestTimeout,
  }) async {
    late final http.Response response;
    try {
      response = await request().timeout(requestTimeout ?? timeout);
    } on TimeoutException {
      throw const ApiException(
        errorCode: 'BACKEND_TIMEOUT',
        message: 'Request to backend timed out.',
      );
    } on SocketException catch (e) {
      throw ApiException(
        errorCode: 'BACKEND_UNREACHABLE',
        message: 'Could not reach backend server (${e.message}).',
      );
    } on http.ClientException catch (e) {
      throw ApiException(
        errorCode: 'BACKEND_UNREACHABLE',
        message: 'Network error communicating with backend (${e.message}).',
      );
    } on FormatException {
      throw const ApiException(
        errorCode: 'INVALID_BACKEND_URL',
        message: 'Invalid backend server URL configured.',
      );
    }

    Map<String, dynamic> decoded;
    try {
      final raw = jsonDecode(utf8.decode(response.bodyBytes));
      decoded = raw is Map<String, dynamic> ? raw : <String, dynamic>{};
    } catch (_) {
      decoded = <String, dynamic>{};
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return decoded;
    }

    final errorCode = (decoded['error_code'] as String?) ??
        (decoded['code'] as String?) ??
        'HTTP_${response.statusCode}';
    final rawMessage = decoded['message'] ?? decoded['detail'];
    final message = (rawMessage is String && rawMessage.trim().isNotEmpty)
        ? rawMessage
        : 'Backend returned error status ${response.statusCode}.';
    final rawDetails = decoded['details'];
    final details = rawDetails is Map<String, dynamic>
        ? rawDetails
        : const <String, dynamic>{};
    throw ApiException(
      statusCode: response.statusCode,
      errorCode: errorCode,
      message: message,
      details: details,
    );
  }
}
