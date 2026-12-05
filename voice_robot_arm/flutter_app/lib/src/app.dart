import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:voice_robot_arm/src/core/theme/app_theme.dart';
import 'package:voice_robot_arm/src/features/voice_control/presentation/screens/main_shell_screen.dart';

class VoiceRobotArmApp extends StatelessWidget {
  final bool autoInitialize;

  const VoiceRobotArmApp({super.key, this.autoInitialize = true});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'VoiceRobotArm',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      supportedLocales: const [
        Locale('en'),
        Locale('ar'),
      ],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: MainShellScreen(autoInitialize: autoInitialize),
    );
  }
}
