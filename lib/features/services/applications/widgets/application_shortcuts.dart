import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../../core/services/device_calendar.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/services/application.dart';
import '../../../../l10n/l10n.dart';
import '../../../home/home_links.dart' show openLink;
import '../../../places/utils/directions.dart';
import 'application_calendar.dart';

/// Başvuru kartının kısayolları (site gibi): onaylı kayıtta Takvime ekle ve Yol tarifi, sunucu önerdiyse Yeni döneme
/// kaydol. Bilgisi olmayan kısayol çizilmez; hiçbiri yoksa yer kaplamaz.
class ApplicationShortcuts extends StatelessWidget {
  const ApplicationShortcuts({super.key, required this.app, required this.now, this.readOnly = false});

  final Application app;
  final DateTime now;

  /// Çocuk oturumu: "Yeni döneme kaydol" (başvuru) veliye ait, gösterilmez; takvim ve yol tarifi kalır.
  final bool readOnly;

  bool get _approved => app.status == ApplicationStatus.approved || app.status == ApplicationStatus.accepted;

  Uri? get _directions => !_approved
      ? null
      : directionsUri(app.placeLat, app.placeLng) ??
            (app.placeAddress == null
                ? null
                : directionsUriForAddress([app.placeName, app.placeAddress!].where((s) => s.isNotEmpty).join(', ')));

  /// iOS'ta takvim eklentisi haftada tek gün yineleyebilir: birden çok ders günü varsa hangisinin ekleneceği sorulur.
  Future<void> _addToCalendar(BuildContext context) async {
    final l = context.l10n;
    final events = applicationCalendarEvents(
      app,
      now: now,
      perWeekday: defaultTargetPlatform == TargetPlatform.iOS,
      note: l.basvuruCalendarNote,
    );
    if (events.isEmpty) return;
    var event = events.first.$2;
    if (events.length > 1) {
      final picked = await AppSheet.show<int>(context, builder: (_) => _DayPicker(events: events, schedule: app.schedule!));
      if (picked == null || !context.mounted) return;
      event = events[picked].$2;
    }
    addToDeviceCalendar(context, event, failureMessage: l.eventCalendarFailed);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final calendar = _approved && applicationCalendarEvents(app, now: now, perWeekday: false).isNotEmpty;
    final directions = _directions;
    final next = readOnly ? null : app.nextTermLink;
    if (!calendar && directions == null && next == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (next != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: AppButton(
                label: l.basvuruNextTerm,
                // Süren kayıtta sarı düğme QR'ındır.
                variant: app.isActive ? AppButtonVariant.outline : AppButtonVariant.cta,
                size: AppButtonSize.medium,
                onPressed: () => openLink(context, next),
              ),
            ),
          if (calendar || directions != null)
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              children: [
                if (calendar)
                  AppButton.text(label: l.eventAddToCalendar, icon: AppIcons.calendar, expand: false, onPressed: () => _addToCalendar(context)),
                if (directions != null)
                  AppButton.text(
                    label: l.oppDirections,
                    icon: AppIcons.pin,
                    expand: false,
                    semanticLabel: app.placeName.isEmpty ? null : '${l.oppDirections}, ${app.placeName}',
                    onPressed: () => openDirections(context, directions, failureMessage: l.placeDirectionsFailed),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _DayPicker extends StatelessWidget {
  const _DayPicker({required this.events, required this.schedule});

  final List<(int, Object)> events;
  final LessonSchedule schedule;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final lang = Localizations.localeOf(context).languageCode;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: Text(l.basvuruCalendarDayTitle, style: AppTypography.display(20))),
        const SizedBox(height: 6),
        Text(l.basvuruCalendarDayMessage, style: AppTypography.body(14, color: context.palette.mut)),
        const SizedBox(height: 14),
        for (final (i, (weekday, _)) in events.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: AppButton(
              // 1 Ocak 2024 pazartesidir.
              label: '${Fmt.pattern('EEEE', lang).format(DateTime(2024, 1, weekday))} · ${schedule.startTime}–${schedule.endTime}',
              variant: AppButtonVariant.outlineInk,
              size: AppButtonSize.medium,
              onPressed: () => Navigator.of(context).pop(i),
            ),
          ),
      ],
    );
  }
}
