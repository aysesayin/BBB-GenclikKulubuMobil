import '../../../../core/base/base_view_model.dart';
import '../../../../data/models/services/payment.dart';
import '../../../../data/models/training/athlete_dues.dart';

/// Ödenecek ayların seçimi (site `utils/aidat.ts`): ödeme en eski ödenmemiş aydan başlar, ay atlanmaz. Seçim bu yüzden
/// hep ödenebilir ayların baştan kesintisiz bir dilimidir; [selected] o dilimin uzunluğudur.
class DuesPayViewModel extends BaseViewModel {
  DuesPayViewModel(this.athlete) : months = athlete.payableMonths;

  final AthleteDues athlete;
  final List<DuesMonth> months;

  /// En eski ay seçili başlar.
  int _count = 1;
  bool _confirmed = false;

  /// "Sporcuyu, grubu ve seçilen ayları kontrol ettim".
  bool get confirmed => _confirmed;

  List<DuesMonth> get selected => months.take(_count).toList();
  bool isSelected(DuesMonth m) => months.indexOf(m) < _count && months.contains(m);

  /// Ay işaretlenince ondan eskiler de işaretlenir; işareti kalkınca ondan yeniler de kalkar. Seçim değişince onay
  /// yeniden istenir.
  void toggle(DuesMonth m, {required bool value}) {
    final i = months.indexOf(m);
    if (i < 0) return;
    final next = value ? i + 1 : i;
    if (next == _count) return;
    _count = next;
    _confirmed = false;
    notify();
  }

  void confirm({required bool value}) {
    _confirmed = value;
    notify();
  }

  /// Seçilen ayların toplamı; kuruşla toplanır (0,1 + 0,2 kayması olmasın).
  num get total {
    final cents = selected.fold(0, (t, m) => t + (m.amount * 100).round());
    return cents % 100 == 0 ? cents ~/ 100 : cents / 100;
  }

  bool get canPay => _count > 0 && _confirmed;

  DuesTarget get target => DuesTarget(athleteId: athlete.id, months: [for (final m in selected) m.key]);
}
