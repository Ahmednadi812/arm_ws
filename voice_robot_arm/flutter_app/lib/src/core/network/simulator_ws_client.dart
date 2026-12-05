import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:voice_robot_arm/src/core/config/backend_config.dart';
import 'package:voice_robot_arm/src/features/voice_control/domain/command_models.dart';
import 'package:voice_robot_arm/src/features/voice_control/domain/pipeline_state.dart';

abstract interface class SimulatorWebSocketClient {
  Future<void> connect({
    required BackendConnectionConfig config,
    required void Function(RobotStatus status) onStateUpdate,
    required void Function(SimulationSocketStatus status, String? error) onStatusChanged,
  });

  Future<void> disconnect();
  void dispose();
}

class IoSimulatorWebSocketClient implements SimulatorWebSocketClient {
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _subscription;
  Timer? _reconnectTimer;
  bool _manuallyClosed = false;
  int _reconnectAttempts = 0;

  BackendConnectionConfig? _lastConfig;
  void Function(RobotStatus status)? _onStateUpdate;
  void Function(SimulationSocketStatus status, String? error)? _onStatusChanged;

  static Uri buildWebSocketUri(String baseUrl) {
    final parsed = Uri.parse(baseUrl.trim().replaceAll(RegExp(r'/+$'), ''));
    final wsScheme = parsed.scheme == 'https' ? 'wss' : 'ws';
    return parsed.replace(
      scheme: wsScheme,
      path: '${parsed.path}/ws/simulator',
    );
  }

  @override
  Future<void> connect({
    required BackendConnectionConfig config,
    required void Function(RobotStatus status) onStateUpdate,
    required void Function(SimulationSocketStatus status, String? error) onStatusChanged,
  }) async {
    _manuallyClosed = false;
    _lastConfig = config;
    _onStateUpdate = onStateUpdate;
    _onStatusChanged = onStatusChanged;

    _reconnectTimer?.cancel();
    await _closeSocketOnly();

    if (!config.hasToken) {
      onStatusChanged(
        SimulationSocketStatus.error,
        'API Token required for simulation stream.',
      );
      return;
    }

    onStatusChanged(
      _reconnectAttempts > 0
          ? SimulationSocketStatus.reconnecting
          : SimulationSocketStatus.connecting,
      null,
    );

    try {
      final wsUri = buildWebSocketUri(config.baseUrl);
      final channel = IOWebSocketChannel.connect(
        wsUri,
        headers: {'Authorization': 'Bearer ${config.apiToken.trim()}'},
        pingInterval: const Duration(seconds: 10),
        connectTimeout: const Duration(seconds: 6),
      );
      _channel = channel;

      _subscription = channel.stream.listen(
        (dynamic raw) {
          try {
            final decoded = jsonDecode(raw.toString());
            if (decoded is Map<String, dynamic>) {
              if (decoded['type'] == 'state_snapshot' &&
                  decoded['data'] is Map<String, dynamic>) {
                _reconnectAttempts = 0;
                onStatusChanged(SimulationSocketStatus.connected, null);
                onStateUpdate(
                  RobotStatus.fromJson(decoded['data'] as Map<String, dynamic>),
                );
              }
            }
          } catch (e) {
            onStatusChanged(
              SimulationSocketStatus.error,
              'Invalid simulation message ($e)',
            );
          }
        },
        onError: (Object err) {
          _handleDrop('Simulation stream error: $err');
        },
        onDone: () {
          if (!_manuallyClosed) {
            _handleDrop('Simulation stream closed.');
          }
        },
        cancelOnError: true,
      );

      await channel.ready;
      if (!_manuallyClosed) {
        _reconnectAttempts = 0;
        onStatusChanged(SimulationSocketStatus.connected, null);
      }
    } catch (e) {
      _handleDrop('Could not connect to simulation stream ($e)');
    }
  }

  void _handleDrop(String reason) {
    if (_manuallyClosed) return;
    _reconnectAttempts += 1;
    final delaySeconds = (_reconnectAttempts * 2).clamp(2, 10);
    _onStatusChanged?.call(SimulationSocketStatus.reconnecting, reason);
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(Duration(seconds: delaySeconds), () {
      final cfg = _lastConfig;
      final onState = _onStateUpdate;
      final onStatus = _onStatusChanged;
      if (!_manuallyClosed && cfg != null && onState != null && onStatus != null) {
        connect(
          config: cfg,
          onStateUpdate: onState,
          onStatusChanged: onStatus,
        );
      }
    });
  }

  Future<void> _closeSocketOnly() async {
    await _subscription?.cancel();
    _subscription = null;
    await _channel?.sink.close();
    _channel = null;
  }

  @override
  Future<void> disconnect() async {
    _manuallyClosed = true;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _reconnectAttempts = 0;
    await _closeSocketOnly();
    _onStatusChanged?.call(SimulationSocketStatus.disconnected, null);
  }

  @override
  void dispose() {
    _manuallyClosed = true;
    _reconnectTimer?.cancel();
    _subscription?.cancel();
    _channel?.sink.close();
  }
}
