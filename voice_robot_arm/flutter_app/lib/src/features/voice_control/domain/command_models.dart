import 'dart:math' as math;

enum ExecutionMode {
  simulation('SIMULATION'),
  hardwareUnconfigured('HARDWARE_UNCONFIGURED'),
  hardware('HARDWARE'),
  unknown('UNKNOWN');

  final String wireValue;
  const ExecutionMode(this.wireValue);

  static ExecutionMode fromWire(String? value) {
    return ExecutionMode.values.firstWhere(
      (e) => e.wireValue == value,
      orElse: () => ExecutionMode.unknown,
    );
  }
}

enum InterpretationStatus {
  valid('VALID'),
  ambiguous('AMBIGUOUS'),
  unsupported('UNSUPPORTED'),
  unrecognized('UNRECOGNIZED');

  final String wireValue;
  const InterpretationStatus(this.wireValue);

  static InterpretationStatus fromWire(String? value) {
    return InterpretationStatus.values.firstWhere(
      (e) => e.wireValue == value,
      orElse: () => InterpretationStatus.unrecognized,
    );
  }
}

class CommandDescriptor {
  final String command;
  final String descriptionEn;
  final String descriptionAr;
  final bool provisional;

  const CommandDescriptor({
    required this.command,
    required this.descriptionEn,
    required this.descriptionAr,
    required this.provisional,
  });

  factory CommandDescriptor.fromJson(Map<String, dynamic> json) {
    return CommandDescriptor(
      command: json['command'] as String,
      descriptionEn: (json['description_en'] as String?) ?? '',
      descriptionAr: (json['description_ar'] as String?) ?? '',
      provisional: (json['provisional'] as bool?) ?? true,
    );
  }
}

class BackendHealth {
  final String status;
  final ExecutionMode executionMode;
  final bool isSimulated;
  final String robotAdapter;
  final bool adapterConnected;
  final bool authConfigured;

  const BackendHealth({
    required this.status,
    required this.executionMode,
    required this.isSimulated,
    required this.robotAdapter,
    required this.adapterConnected,
    required this.authConfigured,
  });

  factory BackendHealth.fromJson(Map<String, dynamic> json) {
    return BackendHealth(
      status: (json['status'] as String?) ?? 'degraded',
      executionMode: ExecutionMode.fromWire(json['execution_mode'] as String?),
      isSimulated: (json['is_simulated'] as bool?) ?? true,
      robotAdapter: (json['robot_adapter'] as String?) ?? 'unknown',
      adapterConnected: (json['adapter_connected'] as bool?) ?? false,
      authConfigured: (json['auth_configured'] as bool?) ?? false,
    );
  }
}

class SimulatedPose {
  final double x;
  final double y;
  final double z;

  const SimulatedPose({required this.x, required this.y, required this.z});

  factory SimulatedPose.fromJson(Map<String, dynamic> json) {
    return SimulatedPose(
      x: (json['x'] as num).toDouble(),
      y: (json['y'] as num).toDouble(),
      z: (json['z'] as num).toDouble(),
    );
  }

  Map<String, dynamic> toJson() => {'x': x, 'y': y, 'z': z};
}

class JointStateInfo {
  final String name;
  final double positionRad;
  final double minRad;
  final double maxRad;
  final String axis;
  final String? mimicOf;

  const JointStateInfo({
    required this.name,
    required this.positionRad,
    required this.minRad,
    required this.maxRad,
    required this.axis,
    this.mimicOf,
  });

  double get positionDegrees => positionRad * (180.0 / math.pi);

  factory JointStateInfo.fromJson(Map<String, dynamic> json) {
    return JointStateInfo(
      name: (json['name'] as String?) ?? '',
      positionRad: (json['position_rad'] as num?)?.toDouble() ?? 0.0,
      minRad: (json['min_rad'] as num?)?.toDouble() ?? -1.5708,
      maxRad: (json['max_rad'] as num?)?.toDouble() ?? 1.5708,
      axis: (json['axis'] as String?) ?? 'Z',
      mimicOf: json['mimic_of'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'position_rad': positionRad,
        'min_rad': minRad,
        'max_rad': maxRad,
        'axis': axis,
        'mimic_of': mimicOf,
      };
}

class RobotStatus {
  final ExecutionMode executionMode;
  final bool isSimulated;
  final bool hardwareConnected;
  final String adapterName;
  final bool connected;
  final String motionState;
  final String gripperState;
  final bool emergencyStopped;
  final bool physicalEstopVerified;
  final String? lastCommand;
  final SimulatedPose? simulatedPose;
  final List<JointStateInfo> jointStates;
  final String modelNotice;
  final List<String> warnings;

  const RobotStatus({
    required this.executionMode,
    required this.isSimulated,
    required this.hardwareConnected,
    required this.adapterName,
    required this.connected,
    required this.motionState,
    required this.gripperState,
    required this.emergencyStopped,
    required this.physicalEstopVerified,
    this.lastCommand,
    this.simulatedPose,
    this.jointStates = const [],
    this.modelNotice = '',
    this.warnings = const [],
  });

  factory RobotStatus.fromJson(Map<String, dynamic> json) {
    final poseMap = json['simulated_pose'] as Map<String, dynamic>?;
    final jointsRaw = json['joint_states'] as List<dynamic>? ?? const [];
    final warningsRaw = json['warnings'] as List<dynamic>? ?? const [];
    return RobotStatus(
      executionMode: ExecutionMode.fromWire(json['execution_mode'] as String?),
      isSimulated: (json['is_simulated'] as bool?) ?? true,
      hardwareConnected: (json['hardware_connected'] as bool?) ?? false,
      adapterName: (json['adapter_name'] as String?) ?? 'unknown',
      connected: (json['connected'] as bool?) ?? false,
      motionState: (json['motion_state'] as String?) ?? 'UNKNOWN',
      gripperState: (json['gripper_state'] as String?) ?? 'UNKNOWN',
      emergencyStopped: (json['emergency_stopped'] as bool?) ?? false,
      physicalEstopVerified: (json['physical_estop_verified'] as bool?) ?? false,
      lastCommand: json['last_command'] as String?,
      simulatedPose: poseMap != null ? SimulatedPose.fromJson(poseMap) : null,
      jointStates: jointsRaw
          .map((e) => JointStateInfo.fromJson(e as Map<String, dynamic>))
          .toList(),
      modelNotice: (json['model_notice'] as String?) ?? '',
      warnings: warningsRaw.map((e) => e.toString()).toList(),
    );
  }

  Map<String, dynamic> toJson() => {
        'execution_mode': executionMode.wireValue,
        'is_simulated': isSimulated,
        'hardware_connected': hardwareConnected,
        'adapter_name': adapterName,
        'connected': connected,
        'motion_state': motionState,
        'gripper_state': gripperState,
        'emergency_stopped': emergencyStopped,
        'physical_estop_verified': physicalEstopVerified,
        'last_command': lastCommand,
        'simulated_pose': simulatedPose?.toJson(),
        'joint_states': jointStates.map((j) => j.toJson()).toList(),
        'model_notice': modelNotice,
      };
}

class InterpretResult {
  final InterpretationStatus status;
  final String transcript;
  final String normalizedTranscript;
  final String language;
  final String? command;
  final bool backendValidated;
  final String explanation;
  final List<String> candidates;
  final ExecutionMode executionMode;
  final bool isSimulated;

  const InterpretResult({
    required this.status,
    required this.transcript,
    required this.normalizedTranscript,
    required this.language,
    required this.command,
    required this.backendValidated,
    required this.explanation,
    this.candidates = const [],
    required this.executionMode,
    required this.isSimulated,
  });

  factory InterpretResult.fromJson(Map<String, dynamic> json) {
    final candidatesRaw = json['candidates'] as List<dynamic>? ?? const [];
    return InterpretResult(
      status: InterpretationStatus.fromWire(
        json['interpretation_status'] as String?,
      ),
      transcript: (json['transcript'] as String?) ?? '',
      normalizedTranscript: (json['normalized_transcript'] as String?) ?? '',
      language: (json['language'] as String?) ?? 'en',
      command: json['command'] as String?,
      backendValidated: (json['backend_validated'] as bool?) ?? false,
      explanation: (json['explanation'] as String?) ?? '',
      candidates: candidatesRaw.map((e) => e.toString()).toList(),
      executionMode: ExecutionMode.fromWire(json['execution_mode'] as String?),
      isSimulated: (json['is_simulated'] as bool?) ?? true,
    );
  }
}

class ValidationResult {
  final bool valid;
  final String command;
  final String language;
  final ExecutionMode executionMode;
  final bool isSimulated;
  final String message;

  const ValidationResult({
    required this.valid,
    required this.command,
    required this.language,
    required this.executionMode,
    required this.isSimulated,
    required this.message,
  });

  factory ValidationResult.fromJson(Map<String, dynamic> json) {
    return ValidationResult(
      valid: (json['valid'] as bool?) ?? false,
      command: (json['command'] as String?) ?? '',
      language: (json['language'] as String?) ?? 'en',
      executionMode: ExecutionMode.fromWire(json['execution_mode'] as String?),
      isSimulated: (json['is_simulated'] as bool?) ?? true,
      message: (json['message'] as String?) ?? '',
    );
  }
}

class CommandRecord {
  final String commandId;
  final String requestId;
  final String command;
  final String language;
  final String source;
  final String status;
  final ExecutionMode executionMode;
  final bool isSimulated;
  final bool hardwareConnected;
  final String message;
  final String? errorCode;
  final bool duplicateReplay;

  const CommandRecord({
    required this.commandId,
    required this.requestId,
    required this.command,
    required this.language,
    required this.source,
    required this.status,
    required this.executionMode,
    required this.isSimulated,
    required this.hardwareConnected,
    required this.message,
    this.errorCode,
    this.duplicateReplay = false,
  });

  bool get isCompleted => status == 'COMPLETED';

  factory CommandRecord.fromJson(Map<String, dynamic> json) {
    return CommandRecord(
      commandId: (json['command_id'] as String?) ?? '',
      requestId: (json['request_id'] as String?) ?? '',
      command: (json['command'] as String?) ?? '',
      language: (json['language'] as String?) ?? 'en',
      source: (json['source'] as String?) ?? 'manual',
      status: (json['status'] as String?) ?? 'UNKNOWN',
      executionMode: ExecutionMode.fromWire(json['execution_mode'] as String?),
      isSimulated: (json['is_simulated'] as bool?) ?? true,
      hardwareConnected: (json['hardware_connected'] as bool?) ?? false,
      message: (json['message'] as String?) ?? '',
      errorCode: json['error_code'] as String?,
      duplicateReplay: (json['duplicate_replay'] as bool?) ?? false,
    );
  }
}

class StopResult {
  final String status;
  final ExecutionMode executionMode;
  final bool isSimulated;
  final bool hardwareConnected;
  final bool emergencyStopped;
  final bool physicalEstopVerified;
  final String? interruptedCommandId;
  final String message;

  const StopResult({
    required this.status,
    required this.executionMode,
    required this.isSimulated,
    required this.hardwareConnected,
    required this.emergencyStopped,
    required this.physicalEstopVerified,
    this.interruptedCommandId,
    required this.message,
  });

  factory StopResult.fromJson(Map<String, dynamic> json) {
    return StopResult(
      status: (json['status'] as String?) ?? 'STOPPED',
      executionMode: ExecutionMode.fromWire(json['execution_mode'] as String?),
      isSimulated: (json['is_simulated'] as bool?) ?? true,
      hardwareConnected: (json['hardware_connected'] as bool?) ?? false,
      emergencyStopped: (json['emergency_stopped'] as bool?) ?? true,
      physicalEstopVerified: (json['physical_estop_verified'] as bool?) ?? false,
      interruptedCommandId: json['interrupted_command_id'] as String?,
      message: (json['message'] as String?) ?? '',
    );
  }
}

class CommandsOverview {
  final String provisionalNotice;
  final List<CommandDescriptor> supportedCommands;
  final List<CommandRecord> history;

  const CommandsOverview({
    required this.provisionalNotice,
    required this.supportedCommands,
    required this.history,
  });

  factory CommandsOverview.fromJson(Map<String, dynamic> json) {
    final supported = (json['supported_commands'] as List<dynamic>? ?? const [])
        .map((e) => CommandDescriptor.fromJson(e as Map<String, dynamic>))
        .toList();
    final history = (json['history'] as List<dynamic>? ?? const [])
        .map((e) => CommandRecord.fromJson(e as Map<String, dynamic>))
        .toList();
    return CommandsOverview(
      provisionalNotice: (json['provisional_notice'] as String?) ?? '',
      supportedCommands: supported,
      history: history,
    );
  }
}

class ApiException implements Exception {
  final int? statusCode;
  final String errorCode;
  final String message;
  final Map<String, dynamic> details;

  const ApiException({
    this.statusCode,
    required this.errorCode,
    required this.message,
    this.details = const <String, dynamic>{},
  });

  bool? get stopConfirmed {
    final raw = details['stop_confirmed'];
    return raw is bool ? raw : null;
  }

  String? get stopMessage {
    final raw = details['stop_message'];
    return raw is String ? raw : null;
  }

  @override
  String toString() => 'ApiException($errorCode, status=$statusCode): $message';
}
