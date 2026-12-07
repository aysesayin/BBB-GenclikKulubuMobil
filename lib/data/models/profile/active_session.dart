/// Açık oturum (`GET profil/oturumlar` → `OturumOzetiDto`).
class ActiveSession {
  const ActiveSession({
    required this.id,
    required this.deviceType,
    this.deviceName,
    this.ipAddress,
    this.lastUsed,
    this.expiresAt,
    this.isCurrent = false,
  });

  final String id;
  final String deviceType;
  final String? deviceName;
  final String? ipAddress;
  final DateTime? lastUsed;
  final DateTime? expiresAt;

  /// Bu cihazın oturumu: kapatılamaz (çıkış ayrı).
  final bool isCurrent;
}
