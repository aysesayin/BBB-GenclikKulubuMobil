import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/support.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/support/view_model/ticket_detail_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'helpers.dart';

void main() {
  late MockSupportRepository repo;
  final now = DateTime(2026, 12, 2, 10);

  SupportTicketDetail detail({TicketStatus status = TicketStatus.inReview, int messages = 1}) => SupportTicketDetail(
    ticket: SupportTicket(id: 't1', number: '24817', subject: 'Dolap', createdAt: DateTime(2026, 12, 1), status: status),
    description: 'Kilit bozuk',
    messages: [
      for (var i = 0; i < messages; i++)
        SupportMessage(id: 'm$i', author: SupportAuthor.staff, text: 'Yanıt $i', createdAt: DateTime(2026, 12, 1, 12)),
    ],
  );

  setUp(() {
    repo = MockSupportRepository();
    when(() => repo.ticket('t1')).thenAnswer((_) async => Success(detail()));
    when(() => repo.reply(any(), any())).thenAnswer((_) async => const Success<void>(null));
  });

  test('yanıt hemen yazışmaya eklenir; sunucu henüz içermiyorsa yerel mesaj kalır', () async {
    final vm = TicketDetailViewModel(repo, 't1', clock: () => now);
    await vm.load();
    expect(await vm.send('  Teşekkürler  '), isNull);
    verify(() => repo.reply('t1', 'Teşekkürler')).called(1);
    final messages = vm.state.dataOrNull!.messages;
    expect(messages.last.author, SupportAuthor.citizen);
    expect(messages.last.text, 'Teşekkürler');
    await Future<void>.delayed(Duration.zero);
    expect(vm.state.dataOrNull!.messages, hasLength(2), reason: 'sunucu yanıtı 1 mesaj taşıyor → yerel liste korunur');
  });

  test('sunucu güncel yazışmayı döndürünce yerine konur (durum da güncellenir)', () async {
    final vm = TicketDetailViewModel(repo, 't1', clock: () => now);
    await vm.load();
    when(() => repo.ticket('t1')).thenAnswer((_) async => Success(detail(status: TicketStatus.received, messages: 2)));
    await vm.send('Ek bilgi');
    await Future<void>.delayed(Duration.zero);
    expect(vm.state.dataOrNull!.ticket.status, TicketStatus.received);
  });

  test('kapanmış talep: hata döner, durum yeniden okunur; boş mesaj gönderilmez', () async {
    when(() => repo.reply(any(), any()))
        .thenAnswer((_) async => const Failure<void>(ValidationException(code: TicketDetailViewModel.closedCode)));
    final vm = TicketDetailViewModel(repo, 't1', clock: () => now);
    await vm.load();
    expect(await vm.send('   '), isNull);
    verifyNever(() => repo.reply(any(), any()));
    when(() => repo.ticket('t1')).thenAnswer((_) async => Success(detail(status: TicketStatus.closed)));
    final e = await vm.send('Merhaba');
    expect(e?.code, TicketDetailViewModel.closedCode);
    await Future<void>.delayed(Duration.zero);
    expect(vm.state, isA<ViewSuccess<SupportTicketDetail>>());
    expect(vm.state.dataOrNull!.canReply, isFalse);
  });
}
