import '../services/payment.dart' show RefundCredit;

/// Aidat ayının görünen durumu. Ödenmemiş ay son ödeme günü geçtiyse [overdue].
enum DuesMonthStatus { paid, overdue, unpaid, exempt, removed, refunded }

/// Bir ayın aidatı.
class DuesMonth {
  const DuesMonth({required this.key, required this.amount, required this.status, this.dueDate, this.payable = false});

  /// Ayın ilk günü (`2026-11-01`): ödeme isteği aylara bununla başvurur.
  final String key;
  final num amount;
  final DuesMonthStatus status;
  final DateTime? dueDate;

  /// Sunucu bu ayın ödenmesine izin veriyor mu.
  final bool payable;

  bool get open => status == DuesMonthStatus.unpaid || status == DuesMonthStatus.overdue;

  DateTime get date => DateTime.tryParse(key) ?? DateTime(1970);
}

/// Eğitmenin kaydettiği sporcu (kişinin kendisi ya da çocuğu) ve ay ay aidatı.
class AthleteDues {
  const AthleteDues({
    required this.id,
    required this.name,
    this.active = true,
    this.isChild = false,
    this.branch = '',
    this.branchSlug = '',
    this.group = '',
    this.facility = '',
    this.days = const [],
    this.start = '',
    this.end = '',
    this.monthlyFee = 0,
    this.debt = 0,
    this.overdueCount = 0,
    this.paymentOpen = false,
    this.months = const [],
  });

  /// Sporcu kaydının kimliği.
  final String id;
  final String name;

  /// Kayıt pasife alındıysa false.
  final bool active;

  /// Sporcu, hesabın sahibi değil çocuğu.
  final bool isChild;
  final String branch, branchSlug, group, facility;

  /// 1 = Pazartesi … 7 = Pazar.
  final List<int> days;
  final String start, end;
  final num monthlyFee;

  /// Ödenmemiş ayların toplamı.
  final num debt;
  final int overdueCount;

  /// Online aidat ödemesi açık mı (panelden kapatılabilir).
  final bool paymentOpen;

  /// Eskiden yeniye.
  final List<DuesMonth> months;

  /// Bir ödemede en çok bu kadar ay seçilebilir (sunucu sınırı).
  static const maxPayableMonths = 24;

  /// Seçilebilir aylar: ödenmemiş ve sunucunun ödenebilir dediği aylar, eskiden yeniye.
  List<DuesMonth> get payableMonths => (([
    for (final m in months)
      if (m.open && m.payable) m,
  ])..sort((a, b) => a.key.compareTo(b.key))).take(maxPayableMonths).toList();

  /// "Öde" çıkar mı?
  bool get canPay => paymentOpen && payableMonths.isNotEmpty;
}

enum DuesPaymentStatus { pending, paid, failed, renewed, refunded, notApplied }

/// Yapılmış bir aidat ödemesi (geçmiş satırı).
class DuesPayment {
  const DuesPayment({
    required this.id,
    required this.athlete,
    required this.amount,
    required this.status,
    this.branch = '',
    this.refundCredit,
    this.at,
    this.months = const [],
  });

  final String id, athlete, branch;
  final num amount;
  final DuesPaymentStatus status;

  /// İade karta değil bakiyeye ya da kupona yapıldıysa (`iadeYontemi`); karta iadede ve iadesiz ödemede null.
  final RefundCredit? refundCredit;

  /// Sonuç anı, yoksa oluşturma anı.
  final DateTime? at;
  final List<DateTime> months;
}
