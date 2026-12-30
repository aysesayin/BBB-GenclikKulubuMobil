import '../../../core/widgets/app_icons.dart';
import '../../../data/models/buan/buan_task.dart';
import '../../../data/services/live/mappers/buan_mappers.dart';

/// BUAN ekranlarına özgü ikon yolları (tasarım dosyalarındaki `d` dizeleri birebir).
abstract final class BuanIcons {
  static const step =
      'M4 16v-2.4C4 11.5 3 10.5 3 8c0-2.7 1.5-6 4.5-6C9.4 2 10 3.8 10 5.5c0 3.1-2 5.7-2 8.7V16a2 2 0 1 1-4 0zM20 20v-2.4c0-2.1 1-3.1 1-5.6 0-2.7-1.5-6-4.5-6C14.6 6 14 7.8 14 9.5c0 3.1 2 5.7 2 8.7V20a2 2 0 1 0 4 0z';
  static const stepSingle = 'M4 16v-2.4C4 11.5 3 10.5 3 8c0-2.7 1.5-6 4.5-6C9.4 2 10 3.8 10 5.5c0 3.1-2 5.7-2 8.7V16a2 2 0 1 1-4 0z';
  static const play = 'M12 2a10 10 0 1 0 0 20 10 10 0 1 0 0-20zM10 8l6 4-6 4z';
  static const wheel = 'M12 2a10 10 0 1 0 0 20 10 10 0 1 0 0-20zM12 2v20M2 12h20M4.9 4.9l14.2 14.2M19.1 4.9 4.9 19.1';
  static const quiz = 'M12 2a10 10 0 1 0 0 20 10 10 0 1 0 0-20zM9.1 9a3 3 0 0 1 5.8 1c0 2-3 3-3 3M12 17h.01';
  static const idea = 'M9 18h6M10 22h4M12 2a7 7 0 0 0-4 12.7V17h8v-2.3A7 7 0 0 0 12 2z';
  static const invite = 'M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2M9 3a4 4 0 1 0 0 8 4 4 0 1 0 0-8zM19 8v6M22 11h-6';
  static const heart =
      'M19 14c1.5-1.5 3-3.2 3-5.5A5.5 5.5 0 0 0 16.5 3c-1.8 0-3 .5-4.5 2-1.5-1.5-2.7-2-4.5-2A5.5 5.5 0 0 0 2 8.5c0 2.3 1.5 4 3 5.5l7 7z';
  static const brief = 'M3 7h18v13H3zM8 7V4h8v3M3 13h18';
  static const at = 'M12 8a4 4 0 1 0 0 8 4 4 0 1 0 0-8zM16 12v1.5a2.5 2.5 0 0 0 5 0V12a9 9 0 1 0-3.5 7.1';
  static const qr = 'M3 3h7v7H3zM14 3h7v7h-7zM3 14h7v7H3zM14 14h3v3h-3zM21 21h-4v-4';
  static const cam =
      'M14.5 4h-5L7 7H4a2 2 0 0 0-2 2v9a2 2 0 0 0 2 2h16a2 2 0 0 0 2-2V9a2 2 0 0 0-2-2h-3zM12 10a3 3 0 1 0 0 6 3 3 0 1 0 0-6z';
  static const tag =
      'M12.6 2.6A2 2 0 0 0 11.2 2H4a2 2 0 0 0-2 2v7.2a2 2 0 0 0 .6 1.4l8.7 8.7a2.4 2.4 0 0 0 3.4 0l6.6-6.6a2.4 2.4 0 0 0 0-3.4z';
  static const arrowRight = 'M5 12h14M12 5l7 7-7 7';
  static const arrowUp = 'M12 19V5M5 12l7-7 7 7';
  static const arrowDown = 'M12 5v14M5 12l7 7 7-7';
  static const flat = 'M5 12h14';
  static const trophy = 'M6 9H4.5a2.5 2.5 0 0 1 0-5H6M18 9h1.5a2.5 2.5 0 0 0 0-5H18M4 22h16M18 2H6v7a6 6 0 0 0 12 0zM12 15v7';
  static const giftOpen = 'M3 8h18v4H3zM12 8v13M19 12v9H5v-9M7.5 8a2.5 2.5 0 0 1 0-5C11 3 12 8 12 8s1-5 4.5-5a2.5 2.5 0 0 1 0 5';

  // Pazar
  static const game =
      'M6 11h4M8 9v4M15 12h.01M18 10h.01M17.3 5H6.7a4 4 0 0 0-4 3.6L2 15a3 3 0 0 0 5.4 2l1.6-2h6l1.6 2a3 3 0 0 0 5.4-2l-.7-6.4A4 4 0 0 0 17.3 5z';
  static const bag = 'M6 2 3 6v14a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2V6l-3-4zM3 6h18M16 10a4 4 0 0 1-8 0';
  static const cable = 'M3 20h18M6 20V9l6-5 6 5v11M12 4V2M9 13h6';
  static const shirt =
      'M20.4 6.6 16 4l-2 2h-4L8 4 3.6 6.6a1 1 0 0 0-.4 1.2l1.4 3.4a1 1 0 0 0 1.2.6L7 11.4V20a1 1 0 0 0 1 1h8a1 1 0 0 0 1-1v-8.6l1.2.4a1 1 0 0 0 1.2-.6l1.4-3.4a1 1 0 0 0-.6-1.2z';
  static const lang = 'M5 8l6 6M4 14l6-6 2-3M2 5h12M7 2h1M22 22l-5-10-5 10M14 18h6';

  // Pazar hediye çizimleri (18 Ara 2026, A tasarımı): canlı hediyenin adından seçilir (bkz. GiftMappers.icon).
  static const paw =
      'M12 20c-3.2 0-5.5-1.5-5.5-3.6 0-2.4 2.6-4.9 5.5-4.9s5.5 2.5 5.5 4.9c0 2.1-2.3 3.6-5.5 3.6zM3.6 10.5a1.7 2.1 0 1 0 3.4 0 1.7 2.1 0 1 0-3.4 0M7.6 6.2a1.7 2.1 0 1 0 3.4 0 1.7 2.1 0 1 0-3.4 0M13 6.2a1.7 2.1 0 1 0 3.4 0 1.7 2.1 0 1 0-3.4 0M17 10.5a1.7 2.1 0 1 0 3.4 0 1.7 2.1 0 1 0-3.4 0';
  static const cup = 'M4 9h12v5a5 5 0 0 1-5 5H9a5 5 0 0 1-5-5zM16 10h1.5a2.5 2.5 0 0 1 0 5H16M8 3c0 1.5 1 1.5 1 3M12 3c0 1.5 1 1.5 1 3M3 21h14';
  static const boat = 'M3 14l2 5h14l2-5zM6 14V9h12v5M9 9V6h6v3M2 22c2 1 4 1 6 0s4-1 6 0 4 1 6 0';
  static const suitcase = 'M5 8h14a1 1 0 0 1 1 1v10a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1V9a1 1 0 0 1 1-1zM9 8V5h6v3M7 20v2M17 20v2M9 11v6M15 11v6';
  static const speaker = 'M7 2h10a1 1 0 0 1 1 1v18a1 1 0 0 1-1 1H7a1 1 0 0 1-1-1V3a1 1 0 0 1 1-1zM8.5 15a3.5 3.5 0 1 0 7 0 3.5 3.5 0 1 0-7 0M11 7a1 1 0 1 0 2 0 1 1 0 1 0-2 0';
  static const headphones = 'M4 15v-3a8 8 0 0 1 16 0v3M4 15h3v6H5a1 1 0 0 1-1-1zM20 15h-3v6h2a1 1 0 0 0 1-1z';
  static const battery = 'M7 4h10a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2zM10 2h4M13 8l-3 5h4l-3 5';
  static const thermos = 'M9 2h6v3H9zM8 5h8v3l1 2v10a2 2 0 0 1-2 2H9a2 2 0 0 1-2-2V10l1-2zM7 13h10';
  static const watch = 'M8 7h8a2 2 0 0 1 2 2v6a2 2 0 0 1-2 2H8a2 2 0 0 1-2-2V9a2 2 0 0 1 2-2zM9 7l1-4h4l1 4M9 17l1 4h4l1-4M12 10v2l1.5 1.5';
  static const drive = 'M5 3h14a1 1 0 0 1 1 1v16a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1V4a1 1 0 0 1 1-1zM8 17h8M8 7h4v5H8z';
  static const keyboard = 'M2 8h13v9H2zM5 11h1M8 11h1M11 11h1M5 14h7M19 8a3 3 0 0 1 3 3v3a3 3 0 0 1-6 0v-3a3 3 0 0 1 3-3zM19 8v3';
  static const coffee = 'M5 3h14v4H5zM7 7v6M18 7v13M4 21h16M8 13h7v3a2 2 0 0 1-2 2h-3a2 2 0 0 1-2-2zM11 9v2';
  static const tablet = 'M6 2h12a2 2 0 0 1 2 2v16a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2zM11 18h2';
  static const drone = 'M9 10h6v4H9zM9 10 5.5 6.5M15 10l3.5-3.5M9 14l-3.5 3.5M15 14l3.5 3.5M2 6h7M15 6h7M2 18h7M15 18h7';
  static const dryer = 'M14 8a5 5 0 1 1-10 0 5 5 0 1 1 10 0M7 8a2 2 0 1 0 4 0 2 2 0 1 0-4 0M14 6h7v4h-7M7 13l1.5 9h3L10 13';
  static const plane = 'M21 3 3 10.5 9.5 13 12 20l3-5.5 4.5 3.5zM9.5 13 21 3';

  /// Hedef bayrağı ("Hedefim yap").
  static const flag = 'M5 21V4M5 4h12l-2.5 4L17 12H5';

  // Rozetler
  static const museum = 'M3 21h18M5 21V10M19 21V10M9 21v-7M15 21v-7M2 10l10-7 10 7z';
  static const users =
      'M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2M9 3a4 4 0 1 0 0 8 4 4 0 1 0 0-8zM22 21v-2a4 4 0 0 0-3-3.9M16 3.1a4 4 0 0 1 0 7.8';
  static const campfire = 'M3 20h18M7 20l5-9 5 9M12 11V4l4 2-4 2';
  static const waves =
      'M2 18c2 0 2-1.5 4-1.5S8 18 10 18s2-1.5 4-1.5 2 1.5 4 1.5 2-1.5 4-1.5M2 13c2 0 2-1.5 4-1.5S8 13 10 13s2-1.5 4-1.5 2 1.5 4 1.5 2-1.5 4-1.5';
  static const star = 'M12 2l3.1 6.3 6.9 1-5 4.9 1.2 6.8L12 17.8 5.8 21l1.2-6.8-5-4.9 6.9-1z';
  // Sitenin rozet ikonları (panel/shared/ikonlar/yollar.ts, 28 Ara 2026); katalogda olup uygulamada çizimi olmayanlar.
  static const clipboard =
      'M9 5H7a2 2 0 0 0-2 2v12a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2V7a2 2 0 0 0-2-2h-2M9 5a2 2 0 0 1 2-2h2a2 2 0 0 1 2 2M9 5a2 2 0 0 0 2 2h2a2 2 0 0 0 2-2M9 12l2 2 4-4';
  static const shield = 'M12 2l8 3v6c0 5-3.5 9-8 11-4.5-2-8-6-8-11V5zM12 8v4M12 16h.01';
  static const tower = 'M3 21h18M5 21V9l7-5 7 5v12';
  static const mic = 'M12 2a3 3 0 0 1 3 3v6a3 3 0 0 1-6 0V5a3 3 0 0 1 3-3zM5 11a7 7 0 0 0 14 0M12 18v4M8 22h8';
  static const route = 'M6 3a3 3 0 1 0 0 6 3 3 0 1 0 0-6zM18 15a3 3 0 1 0 0 6 3 3 0 1 0 0-6zM6 9v3a3 3 0 0 0 3 3h6a3 3 0 0 1 3 3';
  static const ticket =
      'M3 9V7a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2v2a2 2 0 0 0 0 4v2a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-2a2 2 0 0 0 0-4zM9 9h.01M15 15h.01M15 9l-6 6';
  static const coin = 'M12 3a9 9 0 1 0 0 18 9 9 0 1 0 0-18zM9 8h4a2 2 0 0 1 0 4H9zM9 12h4.5a2 2 0 0 1 0 4H9zM9 8v8';

  /// Görev karosu ikonu. Türü genel (beyan) görevde ikon başlıktan çıkarılır; Keşfet kartıyla aynı seçim
  /// ([BuanMappers.homeLook]: "Adım At Kazan" adım, "Ankete katıl…" anket). Tanınmazsa tür ikonu (✓).
  static String of(BuanTask t) {
    if (t.type != BuanTaskType.declare && t.type != BuanTaskType.unknown) return task(t.type);
    return switch (BuanMappers.homeLook(t).$1) {
      'steps' => step,
      'play' => play,
      'question' => quiz,
      'poll' => AppIcons.poll,
      'phone' => AppIcons.phone,
      'invite' => invite,
      'gift' => wheel,
      'heart' => heart,
      'qr' => qr,
      'camera' => cam,
      'book' => AppIcons.book,
      'calendar' => AppIcons.calendar,
      'game' => game,
      _ => task(t.type),
    };
  }

  /// Görev türü → ikon.
  static String task(BuanTaskType type) => switch (type) {
    BuanTaskType.steps => step,
    BuanTaskType.watch => play,
    BuanTaskType.spin => wheel,
    BuanTaskType.quiz => quiz,
    BuanTaskType.idea => idea,
    BuanTaskType.invite => invite,
    BuanTaskType.volunteer => heart,
    BuanTaskType.biko => brief,
    BuanTaskType.follow => at,
    BuanTaskType.qr => qr,
    BuanTaskType.photo => cam,
    BuanTaskType.declare => AppIcons.check,
    BuanTaskType.survey => AppIcons.poll,
    BuanTaskType.attend => AppIcons.calendar,
    BuanTaskType.appLogin => AppIcons.phone,
    BuanTaskType.games => game,
    BuanTaskType.unknown => AppIcons.sparkle,
  };

  /// API ikon anahtarı → yol (ödül ve rozetler). Bilinmeyen → hediye.
  static String byKey(String key) => switch (key) {
    'game' => game,
    'bag' => bag,
    'book' => AppIcons.book,
    'cable' => cable,
    'shirt' => shirt,
    'cap' => AppIcons.cap,
    'lang' => lang,
    'lunch' => AppIcons.food,
    'step' => stepSingle,
    'flame' => AppIcons.flame,
    'museum' => museum,
    'tag' => tag,
    'quiz' => quiz,
    'users' => users,
    'campfire' => campfire,
    'building' => AppIcons.building,
    'mountain' => AppIcons.mountain,
    'heart' => heart,
    'waves' => waves,
    'trophy' => trophy,
    'camera' => cam,
    'star' => star,
    'clipboard' => clipboard,
    'calendar' => AppIcons.calendar,
    'clock' => AppIcons.clock,
    'pin' => AppIcons.pin,
    'shield' => shield,
    'tower' => tower,
    'mic' => mic,
    'compass' => AppIcons.compass,
    'route' => route,
    'globe' => AppIcons.globe,
    'chat' => AppIcons.chat,
    'ticket' => ticket,
    'coin' => coin,
    'ball' => AppIcons.ball,
    'qr' => qr,
    'music' => AppIcons.music,
    'paw' => paw,
    'cup' => cup,
    'boat' => boat,
    'suitcase' => suitcase,
    'speaker' => speaker,
    'headphones' => headphones,
    'battery' => battery,
    'thermos' => thermos,
    'watch' => watch,
    'drive' => drive,
    'keyboard' => keyboard,
    'coffee' => coffee,
    'tablet' => tablet,
    'drone' => drone,
    'dryer' => dryer,
    'plane' => plane,
    _ => giftOpen,
  };
}
