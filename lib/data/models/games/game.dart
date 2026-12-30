import 'package:freezed_annotation/freezed_annotation.dart';

part 'game.freezed.dart';
part 'game.g.dart';

/// Oyun türü — ikon ve açılış davranışını belirler.
enum GameKind {
  @JsonValue('quiz')
  quiz,
  @JsonValue('whereIsIt')
  whereIsIt,
  @JsonValue('memory')
  memory,
  @JsonValue('dailyWord')
  dailyWord,

  /// Bursa Yapbozu: günün fotoğrafı karışık parçalarla.
  @JsonValue('puzzle')
  puzzle,

  /// Dörtlü Bul: 16 kelimeyi 4'lü gruplara ayır.
  @JsonValue('groups')
  groups,

  /// Hangisi Daha Eski?: iki Bursa yapısından eskisini seç, seri uzar.
  @JsonValue('older')
  older,

  /// Kelime Avı: harf ızgarasında günün temasındaki kelimeleri bul.
  @JsonValue('wordSearch')
  wordSearch,

  /// Hedef Sayı: altı sayı ve dört işlemle günün hedefine ulaş.
  @JsonValue('target')
  target,

  /// Mini Sudoku: 6×6 günlük sudoku.
  @JsonValue('sudoku')
  sudoku,

  /// Hızlı Parmak: karışık 1–25 sayılarına sırayla en kısa sürede dokun (sınırsız, kişisel rekor).
  @JsonValue('speedTap')
  speedTap,

  /// Hızlı Hesap: 60 saniyede olabildiğince çok işlem (sınırsız, kişisel rekor).
  @JsonValue('mathSprint')
  mathSprint,

  /// 2048: aynı sayıları kaydırıp birleştir (sınırsız, kişisel rekor).
  @JsonValue('merge2048')
  merge2048,

  /// Satranç: telefona karşı ya da aynı telefonda iki kişi (sınırsız; kayıtta galibiyet sayısı).
  @JsonValue('chess')
  chess,
  @JsonValue('other')
  other,
}

/// Puan hakkının yenilendiği dönem (canlıda BU'AN görevinin sıklığı): kartta "Bugün / Bu hafta / Bu ay 1/1 hak".
/// [other]: "3 günde 1", "2 haftada 1", "1 kez" gibi takvime oturmayan dönem; kartta yalnız "1/1 hak".
enum GamePeriod {
  @JsonValue('day')
  day,
  @JsonValue('week')
  week,
  @JsonValue('month')
  month,
  @JsonValue('other')
  other,
}

/// Bilinen oyunların kimlikleri (mock `games.json` ve canlıdaki cihaz içi katalog aynı kimlikleri kullanır).
/// Canlıda puan, kodu `oyun-<kimliğin game- sonrası>` olan BU'AN Oyun (`OYUN`) görevinden gelir ([taskCodeOf]).
abstract final class GameIds {
  static const quiz = 'game-bursa-bilgi';
  static const whereIsIt = 'game-nerede-bu';
  static const dailyWord = 'game-gunun-kelimesi';
  static const memory = 'game-hafiza';
  static const puzzle = 'game-bursa-yapbozu';
  static const groups = 'game-dortlu-bul';
  static const older = 'game-hangisi-daha-eski';
  static const wordSearch = 'game-kelime-avi';
  static const target = 'game-hedef-sayi';
  static const sudoku = 'game-mini-sudoku';
  static const speedTap = 'game-hizli-parmak';
  static const mathSprint = 'game-hizli-hesap';
  static const merge2048 = 'game-2048';
  static const chess = 'game-satranc';

  /// `game-nerede-bu` → `oyun-nerede-bu`.
  static String taskCodeOf(String gameId) => 'oyun-${gameId.startsWith('game-') ? gameId.substring(5) : gameId}';

  /// BU'AN listesinde bütün oyun görevlerinin yerine geçen tek satır ("Oyna Kazan"): Oyunlar sayfasını açar.
  static const allGamesTask = 'oyun-hepsi';

  /// Kaldırılan Günün Turu'nun puan kuralları (karar 30 Ara): panelde açık kalsa da listede sayılmaz.
  static const retiredTasks = {'oyun-gunun-turu', 'oyun-haftalik-tur'};

  /// `oyun-nerede-bu` → `game-nerede-bu`; oyun görevi değilse null.
  static String? gameIdOfTask(String taskCode) => taskCode.startsWith('oyun-') ? 'game-${taskCode.substring(5)}' : null;
}

/// `GET /games` öğesi.
@freezed
abstract class Game with _$Game {
  const factory Game({
    required String id,
    required String title,
    @Default('') String description,
    @Default(GameKind.other) GameKind kind,

    /// Kazanılabilecek BU'AN (0 → puansız oyun).
    @Default(0) int reward,

    /// Dönem başına puan hakkı (null → sınırsız pratik). Adı eski: dönem [period]'dur, canlıda haftalık da olabilir.
    int? playsPerDay,
    @Default(0) int playsLeft,

    /// [playsPerDay] hakkının yenilendiği dönem.
    @Default(GamePeriod.day) GamePeriod period,

    /// Hak dolduysa yenileneceği an (canlıda BU'AN görevinin `sonrakiZaman`ı).
    DateTime? nextAvailableAt,
  }) = _Game;

  factory Game.fromJson(Map<String, dynamic> json) => _$GameFromJson(json);
}

/// `GET /games/tournament/current`.
@freezed
abstract class Tournament with _$Tournament {
  const factory Tournament({
    required String id,
    required String title,
    required String gameId,
    required int totalPrize,
    @Default(10) int winnerCount,
    required DateTime endsAt,
    int? rank,
    @Default(0) int participants,
  }) = _Tournament;

  factory Tournament.fromJson(Map<String, dynamic> json) => _$TournamentFromJson(json);
}

/// Bitmiş bir oyunun istemci özeti. Puan sunucuda (canlıda BU'AN görevinde) belirlenir; istemci yalnız ne olduğunu
/// bildirir. [success] false ise (kelime bulunamadı, eşik altı skor) puan istenmez.
@freezed
abstract class GameFinish with _$GameFinish {
  const factory GameFinish({
    /// Tekrar gönderimde aynı kalır (idempotency).
    required String sessionId,
    required int durationMs,
    @Default(0) int moves,
    @Default(0) int score,
    @Default(true) bool success,

    /// Beyan metni olarak gider, ör. "Günün Kelimesi · 4/6". En çok 200 karakter.
    String? summary,

    /// Oynanan içeriğin kimliği (tekrar koruması, karar 17 Ara): aynı bulmaca aynı anahtarı verir (ör. Günün Kelimesi'nin
    /// cevabı, Kelime Avı'nın sıralı kelimeleri). Kişi bu anahtarı daha önceki bir günde doğru çözdüyse puan istenmez
    /// ([GameScoreResult.repeat]). Ezberle kolaylaşmayan içerikte (gün tohumlu karıştırma, üretilen bulmaca) null.
    String? contentKey,
  }) = _GameFinish;
}

/// `POST /games/{id}/score` yanıtı — puan sunucuda hesaplanır.
@freezed
abstract class GameScoreResult with _$GameScoreResult {
  const factory GameScoreResult({
    @Default(0) int awarded,
    int? rank,

    /// Bu dönemin puanı daha önce alındı (oyun yine oynanır).
    @Default(false) bool alreadyClaimed,

    /// Puan panel onayından sonra yüklenecek.
    @Default(false) bool pending,

    /// Misafir: puan için giriş gerekir.
    @Default(false) bool signInRequired,

    /// Tekrar: bu bulmaca daha önceki bir günde çözülmüştü, puan istenmedi (yalnız uygulamada).
    @Default(false) bool repeat,
  }) = _GameScoreResult;

  factory GameScoreResult.fromJson(Map<String, dynamic> json) => _$GameScoreResultFromJson(json);
}

/// Bursa Yapbozu fotoğrafı (canlıda görselli tesis). Fotoğraf yoksa ya da yüklenemezse oyun uygulamadaki çizimle oynanır.
class PuzzlePhoto {
  const PuzzlePhoto({required this.id, required this.title, required this.imageUrl});

  final String id;

  /// Yerin adı (yapboz bitince gösterilir).
  final String title;
  final String imageUrl;
}

/// "Nerede Bu?" turu: fotoğraf (yoksa ad ipucu) + doğru konum. Konum istemcide; puan BU'AN görevinde sınırlı.
@freezed
abstract class WhereRound with _$WhereRound {
  const factory WhereRound({
    required String id,

    /// Yerin adı (cevaptan sonra gösterilir; fotoğraf yoksa soru olarak).
    required String title,
    String? imageUrl,
    required double lat,
    required double lng,
    String? hint,
  }) = _WhereRound;

  factory WhereRound.fromJson(Map<String, dynamic> json) => _$WhereRoundFromJson(json);
}
