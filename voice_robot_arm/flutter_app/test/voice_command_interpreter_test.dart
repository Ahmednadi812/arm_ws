import 'package:flutter_test/flutter_test.dart';
import 'package:voice_robot_arm/src/core/l10n/app_strings.dart';
import 'package:voice_robot_arm/src/features/voice_control/domain/command_models.dart';
import 'package:voice_robot_arm/src/features/voice_control/domain/voice_command_interpreter.dart';

void main() {
  late VoiceCommandInterpreter interpreter;

  setUp(() {
    interpreter = VoiceCommandInterpreter();
  });

  group('VoiceCommandInterpreter', () {
    test('maps English phrases to allowlisted provisional commands', () {
      final res1 = interpreter.interpret(
        transcript: 'Move the arm to the left',
        language: AppLanguage.en,
      );
      expect(res1.status, InterpretationStatus.valid);
      expect(res1.command, 'MOVE_LEFT');

      final res2 = interpreter.interpret(
        transcript: 'Close the gripper',
        language: AppLanguage.en,
      );
      expect(res2.status, InterpretationStatus.valid);
      expect(res2.command, 'CLOSE_GRIPPER');

      final gripPen = interpreter.interpret(
        transcript: 'grip pen',
        language: AppLanguage.en,
      );
      expect(gripPen.status, InterpretationStatus.valid);
      expect(gripPen.command, 'PICK_OBJECT');

      final gripPin = interpreter.interpret(
        transcript: 'grip pin',
        language: AppLanguage.en,
      );
      expect(gripPin.status, InterpretationStatus.valid);
      expect(gripPin.command, 'PICK_OBJECT');

      final grabAPin = interpreter.interpret(
        transcript: 'grab a pin',
        language: AppLanguage.en,
      );
      expect(grabAPin.status, InterpretationStatus.valid);
      expect(grabAPin.command, 'PICK_OBJECT');

      final dropPin = interpreter.interpret(
        transcript: 'drop pin',
        language: AppLanguage.en,
      );
      expect(dropPin.status, InterpretationStatus.valid);
      expect(dropPin.command, 'PLACE_OBJECT');
    });

    test('maps Egyptian and MSA Arabic phrases with normalization', () {
      final openGripper = interpreter.interpret(
        transcript: 'افتح الماسك',
        language: AppLanguage.ar,
      );
      expect(openGripper.status, InterpretationStatus.valid);
      expect(openGripper.command, 'OPEN_GRIPPER');

      final egyptianLeft = interpreter.interpret(
        transcript: 'لف شمال',
        language: AppLanguage.ar,
      );
      expect(egyptianLeft.status, InterpretationStatus.valid);
      expect(egyptianLeft.command, 'MOVE_LEFT');

      final forward = interpreter.interpret(
        transcript: 'حَرِّك للأمام',
        language: AppLanguage.ar,
      );
      expect(forward.status, InterpretationStatus.valid);
      expect(forward.command, 'MOVE_FORWARD');

      final grabPen = interpreter.interpret(
        transcript: 'امسك القلم',
        language: AppLanguage.ar,
      );
      expect(grabPen.status, InterpretationStatus.valid);
      expect(grabPen.command, 'PICK_OBJECT');

      final grabPenNoAl = interpreter.interpret(
        transcript: 'امسك قلم',
        language: AppLanguage.ar,
      );
      expect(grabPenNoAl.status, InterpretationStatus.valid);
      expect(grabPenNoAl.command, 'PICK_OBJECT');

      final placePen = interpreter.interpret(
        transcript: 'سيب القلم',
        language: AppLanguage.ar,
      );
      expect(placePen.status, InterpretationStatus.valid);
      expect(placePen.command, 'PLACE_OBJECT');

      final wake = interpreter.interpret(
        transcript: 'اصحى',
        language: AppLanguage.ar,
      );
      expect(wake.status, InterpretationStatus.valid);
      expect(wake.command, 'WAKE_UP');

      final sleepTask = interpreter.interpret(
        transcript: 'تاسك 2',
        language: AppLanguage.ar,
      );
      expect(sleepTask.status, InterpretationStatus.valid);
      expect(sleepTask.command, 'SLEEP');
    });

    test('rejects ambiguous, negated, numeric, and incomplete phrases', () {
      final conflictingEn = interpreter.interpret(
        transcript: 'Move left and right',
        language: AppLanguage.en,
      );
      expect(conflictingEn.status, InterpretationStatus.ambiguous);
      expect(conflictingEn.command, isNull);

      final conflictingAr = interpreter.interpret(
        transcript: 'افتح واقفل الماسك',
        language: AppLanguage.ar,
      );
      expect(conflictingAr.status, InterpretationStatus.ambiguous);
      expect(conflictingAr.command, isNull);

      final negated = interpreter.interpret(
        transcript: 'Do not open gripper',
        language: AppLanguage.en,
      );
      expect(negated.status, InterpretationStatus.ambiguous);
      expect(negated.command, isNull);

      final jointAngle = interpreter.interpret(
        transcript: 'Rotate joint 2 to 45 degrees',
        language: AppLanguage.en,
      );
      expect(jointAngle.status, InterpretationStatus.unsupported);
      expect(jointAngle.command, isNull);

      final arabicAngle = interpreter.interpret(
        transcript: 'حرك المفصل 90 درجة',
        language: AppLanguage.ar,
      );
      expect(arabicAngle.status, InterpretationStatus.unsupported);
      expect(arabicAngle.command, isNull);

      final incomplete = interpreter.interpret(
        transcript: 'افتح',
        language: AppLanguage.ar,
      );
      expect(incomplete.status, InterpretationStatus.unrecognized);
      expect(incomplete.command, isNull);
    });
  });
}
