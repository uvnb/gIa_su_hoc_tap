/// Cài đặt do phụ huynh chỉnh trong Góc phụ huynh (FR-62, FR-63, FR-50..52).
class AppSettings {
  final double ttsRate; // tốc độ đọc (thang 0..1 của Android) ⚠️ VERIFY nghe thử trên máy
  final double ttsPitch;
  final int breakMinutes; // FR-50: nghỉ giải lao sau N phút
  final int dailyLimitMinutes; // FR-51: 0 = không giới hạn
  final String bedtime; // FR-52: "HH:mm" hoặc "" = tắt
  final String wakeTime; // giờ được dùng lại buổi sáng
  final bool soundEffects;
  final String provider; // "" = theo server | anthropic | openai
  final String tier; // tiet_kiem | can_bang | thong_minh
  final String serverUrl; // "" = dùng API_BASE_URL lúc build
  final String voiceName; // giọng TTS tiếng Việt trên máy ("" = mặc định)
  final String voicePreset; // kiểu giọng: cu_con | co_giao | ban_nho | ong_cu | "" (tự chỉnh)
  final String neuralVoice; // giọng đọc (máy chủ): oash | ocedar | overse (giọng chuẩn) | m45 (nam cũ) | f (nữ)
  final bool kioskMode; // 🔒 khóa máy: chỉ dùng được app này (ghim ứng dụng)
  // ---- Góc trò chơi (bố mẹ chỉnh) ----
  final bool gamesEnabled; // cho phép chơi trò chơi
  final int gameMinutes; // số phút chơi mỗi ngày
  final int gameNeedStudyMinutes; // phải học đủ N phút trong ngày mới mở trò chơi (0 = không cần)
  final int gameDailyGoal; // điểm trò chơi cần đạt để được viết "điều ước" gửi bố mẹ
  final bool gameMusic; // nhạc nền trong trò chơi

  const AppSettings({
    this.ttsRate = 0.42,
    this.ttsPitch = 1.35,
    this.breakMinutes = 20,
    this.dailyLimitMinutes = 45,
    this.bedtime = '21:00',
    this.wakeTime = '06:00',
    this.soundEffects = true,
    this.provider = '',
    this.tier = 'can_bang',
    this.serverUrl = '',
    this.voiceName = '',
    this.voicePreset = 'cu_con',
    this.neuralVoice = 'oash',
    this.kioskMode = true,
    this.gamesEnabled = true,
    this.gameMinutes = 60,
    this.gameNeedStudyMinutes = 0,
    this.gameDailyGoal = 300,
    this.gameMusic = true,
  });

  AppSettings copyWith({
    double? ttsRate,
    double? ttsPitch,
    int? breakMinutes,
    int? dailyLimitMinutes,
    String? bedtime,
    String? wakeTime,
    bool? soundEffects,
    String? provider,
    String? tier,
    String? serverUrl,
    String? voiceName,
    String? voicePreset,
    String? neuralVoice,
    bool? kioskMode,
    bool? gamesEnabled,
    int? gameMinutes,
    int? gameNeedStudyMinutes,
    int? gameDailyGoal,
    bool? gameMusic,
  }) =>
      AppSettings(
        ttsRate: ttsRate ?? this.ttsRate,
        ttsPitch: ttsPitch ?? this.ttsPitch,
        breakMinutes: breakMinutes ?? this.breakMinutes,
        dailyLimitMinutes: dailyLimitMinutes ?? this.dailyLimitMinutes,
        bedtime: bedtime ?? this.bedtime,
        wakeTime: wakeTime ?? this.wakeTime,
        soundEffects: soundEffects ?? this.soundEffects,
        provider: provider ?? this.provider,
        tier: tier ?? this.tier,
        serverUrl: serverUrl ?? this.serverUrl,
        voiceName: voiceName ?? this.voiceName,
        voicePreset: voicePreset ?? this.voicePreset,
        neuralVoice: neuralVoice ?? this.neuralVoice,
        kioskMode: kioskMode ?? this.kioskMode,
        gamesEnabled: gamesEnabled ?? this.gamesEnabled,
        gameMinutes: gameMinutes ?? this.gameMinutes,
        gameNeedStudyMinutes: gameNeedStudyMinutes ?? this.gameNeedStudyMinutes,
        gameDailyGoal: gameDailyGoal ?? this.gameDailyGoal,
        gameMusic: gameMusic ?? this.gameMusic,
      );

  Map<String, dynamic> toMap() => {
        'ttsRate': ttsRate,
        'ttsPitch': ttsPitch,
        'breakMinutes': breakMinutes,
        'dailyLimitMinutes': dailyLimitMinutes,
        'bedtime': bedtime,
        'wakeTime': wakeTime,
        'soundEffects': soundEffects,
        'provider': provider,
        'tier': tier,
        'serverUrl': serverUrl,
        'voiceName': voiceName,
        'voicePreset': voicePreset,
        'neuralVoice': neuralVoice,
        'neuralVoiceV': 2,
        'kioskMode': kioskMode,
        'gamesEnabled': gamesEnabled,
        'gameMinutes': gameMinutes,
        'gameNeedStudyMinutes': gameNeedStudyMinutes,
        'gameDailyGoal': gameDailyGoal,
        'gameMusic': gameMusic,
      };

  factory AppSettings.fromMap(Map<dynamic, dynamic>? m) {
    if (m == null) return const AppSettings();
    const d = AppSettings();
    return AppSettings(
      ttsRate: (m['ttsRate'] as num?)?.toDouble() ?? d.ttsRate,
      ttsPitch: (m['ttsPitch'] as num?)?.toDouble() ?? d.ttsPitch,
      breakMinutes: (m['breakMinutes'] as int?) ?? d.breakMinutes,
      dailyLimitMinutes: (m['dailyLimitMinutes'] as int?) ?? d.dailyLimitMinutes,
      bedtime: (m['bedtime'] as String?) ?? d.bedtime,
      wakeTime: (m['wakeTime'] as String?) ?? d.wakeTime,
      soundEffects: (m['soundEffects'] as bool?) ?? d.soundEffects,
      provider: (m['provider'] as String?) ?? d.provider,
      tier: (m['tier'] as String?) ?? d.tier,
      serverUrl: (m['serverUrl'] as String?) ?? d.serverUrl,
      voiceName: (m['voiceName'] as String?) ?? d.voiceName,
      voicePreset: (m['voicePreset'] as String?) ?? '',
      // 05/12/2026: giọng nam cũ mặc định (m45, chất lượng thấp) → tự chuyển sang giọng chuẩn "Thầy chuẩn"
      neuralVoice: ((m['neuralVoiceV'] as int?) ?? 1) < 2 && ((m['neuralVoice'] as String?) ?? 'm45') == 'm45'
          ? d.neuralVoice
          : (m['neuralVoice'] as String?) ?? d.neuralVoice,
      kioskMode: (m['kioskMode'] as bool?) ?? d.kioskMode,
      gamesEnabled: (m['gamesEnabled'] as bool?) ?? d.gamesEnabled,
      gameMinutes: (m['gameMinutes'] as int?) ?? d.gameMinutes,
      gameNeedStudyMinutes: (m['gameNeedStudyMinutes'] as int?) ?? d.gameNeedStudyMinutes,
      gameDailyGoal: (m['gameDailyGoal'] as int?) ?? d.gameDailyGoal,
      gameMusic: (m['gameMusic'] as bool?) ?? d.gameMusic,
    );
  }

  /// FR-52: có đang trong giờ ngủ không.
  bool isBedtime(DateTime now) {
    final bed = _parse(bedtime), wake = _parse(wakeTime);
    if (bed == null) return false;
    final minutes = now.hour * 60 + now.minute;
    final w = wake ?? 6 * 60;
    if (bed > w) return minutes >= bed || minutes < w; // ví dụ 21:00 → 06:00
    return minutes >= bed && minutes < w;
  }

  static int? _parse(String hhmm) {
    final p = hhmm.split(':');
    if (p.length != 2) return null;
    final h = int.tryParse(p[0]), m = int.tryParse(p[1]);
    if (h == null || m == null) return null;
    return h * 60 + m;
  }
}

/// Kiểu giọng dễ thương cho trẻ nhỏ: chỉnh cao độ + tốc độ của giọng TTS (miễn phí, chạy trên máy).
class VoicePreset {
  final String id;
  final String emoji;
  final String label;
  final double rate;
  final double pitch;
  const VoicePreset(this.id, this.emoji, this.label, this.rate, this.pitch);
}

const voicePresets = [
  VoicePreset('cu_con', '🧒', 'Nhà khoa học nhí', 0.42, 1.35),
  VoicePreset('co_giao', '🌸', 'Cô giáo dịu dàng', 0.44, 1.12),
  VoicePreset('ban_nho', '🎈', 'Bạn nhỏ vui vẻ', 0.5, 1.55),
  VoicePreset('ong_cu', '👴', 'Giáo sư hiền từ', 0.4, 0.88),
];

/// Giọng người thật của Einstein (máy chủ đọc bằng Piper). Nam: bộ VIVOS (65 người đọc) – chọn theo cao độ đo được.
class NeuralVoice {
  final String id, emoji, label;
  const NeuralVoice(this.id, this.emoji, this.label);
  bool get male => id.startsWith('m') || id.startsWith('o');
}

/// "o…" = giọng chuẩn (OpenAI, đọc tiếng Việt chuẩn miền Bắc); "f" = giọng nữ Piper (miễn phí, chạy cả khi mất mạng).
/// Giọng nam Piper "m45" (dữ liệu VIVOS, chỉ dùng phi thương mại) không còn cho chọn; máy chủ vẫn đọc được cho app cũ.
const neuralVoices = [
  NeuralVoice('oash', '🧑‍🏫', 'Thầy chuẩn'),
  NeuralVoice('ocedar', '👨‍🏫', 'Thầy trầm ấm'),
  NeuralVoice('overse', '🧔', 'Thầy vui tươi'),
  NeuralVoice('f', '👩', 'Nữ (miễn phí)'),
];
