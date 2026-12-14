import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:provider/provider.dart';

import '../../../data/models/services/registration_status.dart';
import '../../../l10n/l10n.dart';
import '../../services/widgets/registration_notice.dart';
import '../view_model/event_detail_view_model.dart';

/// Kayıt kapalı / dolu / açılış bilgisi ve geri sayım; sıfırda program yeniden çekilir, açılınca duyurulur.
class EventRegistrationBox extends StatelessWidget {
  const EventRegistrationBox({super.key, required this.status});

  final RegistrationStatus status;

  Future<void> _opened(BuildContext context, EventDetailViewModel vm) async {
    final text = context.l10n.kytOpened;
    final view = View.of(context);
    final dir = Directionality.of(context);
    if (await vm.registrationTick()) SemanticsService.sendAnnouncement(view, text, dir);
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<EventDetailViewModel>();
    return RegistrationNotice(
      status: status,
      margin: const EdgeInsets.only(top: 16),
      exhausted: vm.registrationExhausted,
      onOpened: () => _opened(context, vm),
      onRefresh: vm.refreshRegistration,
    );
  }
}
