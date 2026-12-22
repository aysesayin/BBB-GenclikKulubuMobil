import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/di/locator.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/router/routes.dart';
import '../../../core/session/session_controller.dart';
import '../../../data/repositories/consent_repository.dart';

/// Başvuru formunu sarar (site `basvuru/[programId]` ile aynı): açılışta bir kez onay durumuna bakılır, bekleyen metin
/// varsa form doldurulmadan Onaylarım açılır ve onaydan sonra forma dönülür. Sunucu kapısı aynı kalır: onaysız kayıt
/// [missingCode] ile reddedilir (formdaki "Onayları ver" bağlantısı yedek). Durum okunamazsa form engellenmez.
/// Metinler kurum bazlıdır (proje kararı 0015): [programId] ile programın kurumunun seti okunur ve onaylanır.
class ConsentGate extends StatefulWidget {
  const ConsentGate({super.key, this.programId, required this.child});

  final String? programId;
  final Widget child;

  static const missingCode = 'sepet.onay_eksik';

  /// Onaylarım'ı açar ([programId] verilirse o programın kurumunun seti, program yoksa [institutionId] kurumunun seti:
  /// antrenman kaydı onayı, site `?kurum=`); bekleyen kalmadıysa true döner.
  static Future<bool> open(BuildContext context, {String? programId, String? institutionId}) async {
    final set = programId != null && programId.isNotEmpty
        ? '&program=${Uri.encodeQueryComponent(programId)}'
        : institutionId != null && institutionId.isNotEmpty
            ? '&kurum=${Uri.encodeQueryComponent(institutionId)}'
            : '';
    return await context.push<bool>('${Routes.consents}?donus=1$set') ?? false;
  }

  @override
  State<ConsentGate> createState() => _ConsentGateState();
}

class _ConsentGateState extends State<ConsentGate> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_check()));
  }

  Future<void> _check() async {
    if (!ApiConfig.isLive || !sl.isRegistered<ConsentRepository>()) return;
    if (sl.isRegistered<SessionController>() && !sl<SessionController>().isAuthenticated) return;
    final r = await sl<ConsentRepository>().consents(programId: widget.programId);
    final pending = r.dataOrNull?.any((c) => c.pending) ?? false;
    if (pending && mounted) await ConsentGate.open(context, programId: widget.programId);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
