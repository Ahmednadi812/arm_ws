enum AppLanguage {
  en('en', 'English (US)', 'en_US'),
  ar('ar', 'العربية (مصر)', 'ar_EG');

  final String code;
  final String displayName;
  final String preferredLocaleId;

  const AppLanguage(this.code, this.displayName, this.preferredLocaleId);
}

class AppStrings {
  final AppLanguage language;

  const AppStrings(this.language);

  bool get isArabic => language == AppLanguage.ar;

  String get appTitle => isArabic ? 'التحكم الصوتي بالذراع الآلي' : 'Voice Robot Arm';
  String get voiceTabLabel => isArabic ? 'التحكم الصوتي' : 'Voice Control';
  String get simulationTabLabel => isArabic ? 'المحاكاة 3D' : '3D Simulation';

  String get simulationBanner => isArabic
      ? 'وضع المحاكاة نشط — لا يوجد اتصال بروبوت حقيقي'
      : 'SIMULATION MODE ACTIVE — Software simulator only (no real hardware)';
  String get hardwareUnconfiguredBanner => isArabic
      ? 'وضع الأجهزة الحقيقية غير مُعد بعد — بانتظار مواصفات فريق الروبوت'
      : 'EXTERNAL HARDWARE MODE — Adapter awaiting robotics team specification';
  String get hardwareModeBanner => isArabic
      ? 'وضع الأجهزة الحقيقية نشط — متصل بجسر ROS 2'
      : 'HARDWARE MODE ACTIVE — Connected to ROS 2 robot bridge';
  String get hardwareDisconnectedBanner => isArabic
      ? 'وضع الأجهزة الحقيقية — الاتصال بالروبوت أو جسر ROS 2 منقطع'
      : 'HARDWARE MODE — ROS 2 bridge or robot hardware disconnected';
  String get physicalEstopUnverifiedWarning => isArabic
      ? 'مفتاح الإيقاف الطارئ الفعلي غير موثق بعد — راقب الذراع يدوياً دائماً'
      : 'Physical E-Stop switch not hardware-verified yet — supervise with hand on physical switch';
  String get hardwareModelCaption => isArabic
      ? 'بيانات مفاصل حية (URDF 5-DOF) من جسر ROS 2'
      : 'Live URDF 5-DOF telemetry from ROS 2 bridge';
  String get backendLabel => isArabic ? 'الخادم' : 'Backend';
  String get robotLabel => isArabic ? 'الروبوت / المحاكي' : 'Robot / Simulator';
  String get simStreamLabel => isArabic ? 'بث المحاكاة' : 'Sim Stream';
  String get connected => isArabic ? 'متصل' : 'Connected';
  String get reconnecting => isArabic ? 'إعادة الاتصال...' : 'Reconnecting...';
  String get disconnected => isArabic ? 'غير متصل' : 'Disconnected';
  String get checking => isArabic ? 'جارٍ الفحص...' : 'Checking...';
  String get authMissing => isArabic ? 'رمز المصادقة مفقود' : 'Token Required';

  String get settingsTitle => isArabic ? 'إعدادات الاتصال باللاب توب' : 'Laptop Connection Setup';
  String get laptopHostLabel => isArabic ? 'عنوان IP الخاص باللاب توب' : 'Laptop IP / Host';
  String get laptopPortLabel => isArabic ? 'المنفذ (Port)' : 'Backend Port';
  String get serverUrlLabel => isArabic ? 'عنوان الخادم الكامل' : 'Full Server URL';
  String get apiTokenLabel => isArabic ? 'رمز المصادقة (API Token)' : 'API Bearer Token';
  String get testConnection => isArabic ? 'اختبار الاتصال' : 'Test Connection';
  String get saveSettings => isArabic ? 'حفظ والاتصال' : 'Save & Connect';
  String get refreshStatus => isArabic ? 'تحديث' : 'Refresh';
  String get lanHelpTitle => isArabic
      ? 'كيف تعثر على IP اللاب توب على ويندوز؟'
      : 'How to find your Windows laptop IP';
  String get lanHelpBody => isArabic
      ? '1. افتح PowerShell أو CMD على اللاب توب واكتب: ipconfig\n'
          '2. انسخ عنوان IPv4 لشبكة Wi-Fi (مثال: 192.168.x.x).\n'
          '3. شغّل الخادم بـ --host 0.0.0.0 --port 8000.\n'
          '4. اسمح بالمنفذ 8000 في Windows Firewall على شبكة Private.'
      : '1. Open PowerShell/CMD on the laptop and run: ipconfig\n'
          '2. Copy the Wi-Fi IPv4 address (e.g. 192.168.x.x).\n'
          '3. Start FastAPI with --host 0.0.0.0 --port 8000.\n'
          '4. Allow TCP port 8000 in Windows Firewall (Private network).';

  String get voiceControlTitle => isArabic ? 'الإدخال الصوتي والنصي' : 'Voice & Text Input';
  String get recognitionLanguage => isArabic ? 'لغة التعرف الصوتي' : 'Speech Language';
  String get preferOfflineLabel => isArabic
      ? 'تفضيل التعرف دون إنترنت (يعتمد على حزم الجهاز)'
      : 'Prefer offline recognition (device-dependent)';
  String get offlineCaveat => isArabic
      ? 'ملاحظة: قد لا تتوفر حزمة العامية المصرية دون إنترنت على جميع أجهزة أندرويد.'
      : 'Note: Android Egyptian Arabic offline support depends on Google Speech packs installed on the device.';
  String get tapToSpeak => isArabic ? 'اضغط للتحدث' : 'Tap to Speak';
  String get listeningNow => isArabic ? 'جارٍ الاستماع الآن...' : 'Listening...';
  String get processingSpeech => isArabic ? 'جارٍ معالجة الصوت...' : 'Processing speech...';
  String get stopListening => isArabic ? 'إيقاف' : 'Stop';
  String get cancelAction => isArabic ? 'إلغاء' : 'Cancel';
  String get manualInputHint => isArabic
      ? 'أو اكتب الأمر هنا (مثل: افتح الماسك، امسك القلم، حرك شمال)'
      : 'Or type a command (e.g. "move left", "pick pen", "open gripper")';
  String get interpretManual => isArabic ? 'تفسير وتحقق' : 'Interpret & Validate';
  String get liveTranscriptTitle => isArabic ? 'النص المُلتقط' : 'Transcript';
  String get noTranscriptYet => isArabic
      ? 'لم يتم التقاط أي كلام بعد.'
      : 'No speech captured yet.';

  String get pipelineTitle => isArabic ? 'مراحل التحقق والتنفيذ' : 'Command Pipeline & Confirmation';
  String get stageSpeech => isArabic ? '1. كلام مُلتقط' : '1. Speech Recognized';
  String get stageInterpreted => isArabic ? '2. أمر مُفسَّر' : '2. Valid Command';
  String get stageValidated => isArabic ? '3. اجتاز تحقق الخادم' : '3. Backend Validated';
  String get stageExecuted => isArabic ? '4. تم التنفيذ على المحاكي' : '4. Executed on Simulator';
  String get confirmAndExecute => isArabic ? 'تأكيد وإرسال للتنفيذ' : 'Confirm & Execute';
  String get viewSimulation => isArabic ? 'عرض المحاكاة 3D' : 'Open 3D Simulation';
  String get editTranscript => isArabic ? 'تعديل النص' : 'Edit Text';
  String get retryVoice => isArabic ? 'إعادة المحاولة' : 'Try Again';
  String get emergencyStop => isArabic ? 'إيقاف طارئ (STOP)' : 'EMERGENCY STOP';
  String get resetSimEstop => isArabic ? 'إعادة ضبط إيقاف المحاكي' : 'Reset Simulator E-Stop';
  String get resetHardwareEstop =>
      isArabic ? 'إلغاء الإيقاف الطارئ للروبوت' : 'Reset Robot E-Stop';
  String get resetFullSimulator =>
      isArabic ? 'إعادة تصفير المحاكي' : 'Reset Simulator';
  String get openSettings => isArabic ? 'فتح إعدادات التطبيق' : 'Open App Settings';
  String get commandHistory => isArabic ? 'سجل الأوامر' : 'Command History';
  String get noHistoryYet => isArabic ? 'لا توجد أوامر منفذة بعد.' : 'No commands executed yet.';

  String get simulationScreenTitle => isArabic ? 'المحاكاة ثلاثية الأبعاد الحية' : 'Live 3D Robot Simulation';
  String get resetCamera => isArabic ? 'إعادة الكاميرا' : 'Reset Camera';
  String get reconnectStream => isArabic ? 'إعادة الاتصال' : 'Reconnect';
  String get reloadViewer => isArabic ? 'تحديث العرض' : 'Reload 3D';
  String get jointStatesTitle => isArabic ? 'حالات المفاصل (URDF 5-DOF)' : 'Joint States (URDF 5-DOF)';
  String get lastCommandLabel => isArabic ? 'آخر أمر منفذ' : 'Last Executed Command';
  String get executionStateLabel => isArabic ? 'حالة التنفيذ' : 'Execution State';
  String get viewerErrorTitle => isArabic
      ? 'تعذر تحميل العرض ثلاثي الأبعاد المدمج'
      : 'Embedded 3D Viewer Failed to Load';
  String get urdfPlaceholderCaption => isArabic
      ? 'نموذج حركي معتمد من arm_ws (أشكال هندسية مؤقتة)'
      : 'Verified arm_ws URDF kinematics (provisional link geometry)';
}
