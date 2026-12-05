import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:voice_robot_arm/src/core/config/backend_config.dart';
import 'package:voice_robot_arm/src/core/network/robot_api_client.dart';
import 'package:voice_robot_arm/src/features/voice_control/domain/command_models.dart';

void main() {
  const config = BackendConnectionConfig(
    baseUrl: 'http://10.0.2.2:8000',
    apiToken: 'secret-token-123',
  );

  test('RobotApiClient sends Bearer header and parses interpret/validate/command', () async {
    final mockHttp = MockClient((request) async {
      final headers = {'content-type': 'application/json; charset=utf-8'};
      if (request.url.path == '/command/interpret') {
        expect(request.headers['Authorization'], 'Bearer secret-token-123');
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'interpretation_status': 'VALID',
              'transcript': 'افتح الماسك',
              'normalized_transcript': 'افتح الماسك',
              'language': 'ar',
              'command': 'OPEN_GRIPPER',
              'parameters': {},
              'backend_validated': true,
              'explanation': 'Matched OPEN_GRIPPER',
              'candidates': [],
              'execution_mode': 'SIMULATION',
              'is_simulated': true,
            }),
          ),
          200,
          headers: headers,
        );
      }
      if (request.url.path == '/command/validate') {
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'valid': false,
              'error_code': 'UNKNOWN_COMMAND',
              'message': 'Rejected unknown command',
            }),
          ),
          422,
          headers: headers,
        );
      }
      return http.Response.bytes(
        utf8.encode(
          jsonEncode({
            'command_id': 'cmd_1',
            'request_id': 'req_1',
            'command': 'OPEN_GRIPPER',
            'language': 'ar',
            'source': 'voice',
            'status': 'COMPLETED',
            'execution_mode': 'SIMULATION',
            'is_simulated': true,
            'hardware_connected': false,
            'message': 'Simulated gripper opened.',
          }),
        ),
        200,
        headers: headers,
      );
    });

    final client = RobotApiClient(httpClient: mockHttp);

    final interpret = await client.interpretTranscript(
      config: config,
      transcript: 'افتح الماسك',
      language: 'ar',
    );
    expect(interpret.status, InterpretationStatus.valid);
    expect(interpret.command, 'OPEN_GRIPPER');
    expect(interpret.backendValidated, isTrue);

    expect(
      () => client.validateCommand(
        config: config,
        command: 'BAD_CMD',
        language: 'en',
        source: 'manual',
      ),
      throwsA(
        isA<ApiException>()
            .having((e) => e.statusCode, 'statusCode', 422)
            .having((e) => e.errorCode, 'errorCode', 'UNKNOWN_COMMAND'),
      ),
    );

    final record = await client.sendCommand(
      config: config,
      command: 'OPEN_GRIPPER',
      language: 'ar',
      source: 'voice',
      requestId: 'req_1',
    );
    expect(record.isCompleted, isTrue);
    expect(record.isSimulated, isTrue);

    final parsedStatus = RobotStatus.fromJson({
      'execution_mode': 'SIMULATION',
      'is_simulated': true,
      'hardware_connected': false,
      'adapter_name': 'lightweight_python_simulator',
      'connected': true,
      'motion_state': 'IDLE',
      'gripper_state': 'OPEN',
      'emergency_stopped': false,
      'physical_estop_verified': false,
      'joint_states': [
        {
          'name': 'joint_1',
          'position_rad': 0.35,
          'min_rad': -1.5708,
          'max_rad': 1.5708,
          'axis': 'Z',
        },
      ],
    });
    expect(parsedStatus.jointStates.length, 1);
    expect(parsedStatus.jointStates.first.positionRad, 0.35);
    expect(parsedStatus.toJson()['joint_states'], hasLength(1));
  });
}
