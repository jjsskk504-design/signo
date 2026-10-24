/// User preferences (FR-SET).
class AppSettings {
  const AppSettings({
    this.sessionSize = 20,
    this.dailyNewLimit = 20,
    this.showRomanHint = false,
    this.autoPlayAudio = false,
    this.haptics = true,
    this.swipeSound = true,
    this.speechRate = 1.0,
    this.uiLanguage = 'en',
    this.onboarded = false,
    this.theme = 'dark',
    this.goalMinutes = 0,
  });

  /// Signs a day (today's goal), which is also how many one session
  /// studies; any other number from 1 to [maxSessionSize] can be typed in.
  static const sessionSizes = [5, 10, 16, 20, 30];
  static const maxSessionSize = 100;

  /// Goal times to choose from before a session, in minutes (0: none); any
  /// other from 1 to [maxGoalMinutes] can be typed in.
  static const goalTimes = [0, 5, 10, 15];
  static const maxGoalMinutes = 180;

  /// Screen themes: dark (the default, as the web prototype), light, or as
  /// the device is set.
  static const themes = ['dark', 'light', 'system'];

  /// App languages (FR-SET-01), named in their own language. Scanned signs
  /// are translated into this language.
  /// The app language for a phone locale such as "ja", "zh-Hant" or
  /// "vi-VN"; English when it isn't one of [uiLanguages].
  static String matchLanguage(String? locale) {
    final code = (locale ?? 'en').toLowerCase().split(RegExp('[-_]')).first;
    if (code == 'zh') return 'zh-Hans';
    return uiLanguages.containsKey(code) ? code : 'en';
  }

  static const uiLanguages = {
    'en': 'English',
    'ja': '日本語',
    'zh-Hans': '简体中文',
    'vi': 'Tiếng Việt',
    'ko': '한국어',
  };

  final int sessionSize;
  final int dailyNewLimit;
  final bool showRomanHint;
  final bool autoPlayAudio;
  final bool haptics;

  /// Page-turn sound when a card is swiped away.
  final bool swipeSound;

  /// 1.0 = normal, 0.75 = slow (FR-SET-03).
  final double speechRate;
  final String uiLanguage;

  /// Whether the swipe tutorial has been completed (FR-ONB-03).
  final bool onboarded;

  /// One of [themes].
  final String theme;

  /// The goal time last chosen for a session, in minutes; 0 for none.
  final int goalMinutes;

  AppSettings copyWith({
    int? sessionSize,
    int? dailyNewLimit,
    bool? showRomanHint,
    bool? autoPlayAudio,
    bool? haptics,
    bool? swipeSound,
    double? speechRate,
    String? uiLanguage,
    bool? onboarded,
    String? theme,
    int? goalMinutes,
  }) =>
      AppSettings(
        sessionSize: sessionSize ?? this.sessionSize,
        dailyNewLimit: dailyNewLimit ?? this.dailyNewLimit,
        showRomanHint: showRomanHint ?? this.showRomanHint,
        autoPlayAudio: autoPlayAudio ?? this.autoPlayAudio,
        haptics: haptics ?? this.haptics,
        swipeSound: swipeSound ?? this.swipeSound,
        speechRate: speechRate ?? this.speechRate,
        uiLanguage: uiLanguage ?? this.uiLanguage,
        onboarded: onboarded ?? this.onboarded,
        theme: theme ?? this.theme,
        goalMinutes: goalMinutes ?? this.goalMinutes,
      );

  Map<String, dynamic> toJson() => {
        'sessionSize': sessionSize,
        'dailyNewLimit': dailyNewLimit,
        'showRomanHint': showRomanHint,
        'autoPlayAudio': autoPlayAudio,
        'haptics': haptics,
        'swipeSound': swipeSound,
        'speechRate': speechRate,
        'uiLanguage': uiLanguage,
        'onboarded': onboarded,
        'theme': theme,
        'goalMinutes': goalMinutes,
      };

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    const d = AppSettings();
    return AppSettings(
      sessionSize: ((json['sessionSize'] as int?) ?? d.sessionSize).clamp(1, maxSessionSize),
      dailyNewLimit: json['dailyNewLimit'] as int? ?? d.dailyNewLimit,
      showRomanHint: json['showRomanHint'] as bool? ?? d.showRomanHint,
      autoPlayAudio: json['autoPlayAudio'] as bool? ?? d.autoPlayAudio,
      haptics: json['haptics'] as bool? ?? d.haptics,
      swipeSound: json['swipeSound'] as bool? ?? d.swipeSound,
      speechRate: (json['speechRate'] as num?)?.toDouble() ?? d.speechRate,
      uiLanguage: json['uiLanguage'] as String? ?? d.uiLanguage,
      onboarded: json['onboarded'] as bool? ?? d.onboarded,
      theme: themes.contains(json['theme']) ? json['theme'] as String : d.theme,
      goalMinutes: ((json['goalMinutes'] as int?) ?? d.goalMinutes).clamp(0, maxGoalMinutes),
    );
  }
}
