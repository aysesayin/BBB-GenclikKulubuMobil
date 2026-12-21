import 'dart:async';

import 'package:add_2_calendar/add_2_calendar.dart';
import 'package:flutter/material.dart';

/// Etkinliği cihaz takvimine ekler: Android'de takvim uygulamasının "yeni etkinlik" ekranı (izin gerekmez), iOS'ta sistem
/// penceresi (iOS 17+ izinsiz; 15–16'da takvim izni sorulur). Sonuç beklenmez: eklenti iOS 17+'da sonucu hiç
/// döndürmüyor; yalnız açıkça başarısızsa [failureMessage] çıkar.
void addToDeviceCalendar(BuildContext context, Event event, {required String failureMessage}) {
  final messenger = ScaffoldMessenger.of(context);
  void failed() => messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(failureMessage)));
  unawaited(
    Add2Calendar.addEvent2Cal(event).then(
      (ok) {
        if (!ok) failed();
      },
      onError: (Object _) => failed(),
    ),
  );
}
