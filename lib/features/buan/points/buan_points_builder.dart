import 'dart:async';

import 'package:flutter/widgets.dart';

import 'buan_points_store.dart';

/// [BuanPointsBuilder]'ın verdiği an: gösterilen puan, yüklenmemiş toplam ve ayrıntısı.
typedef BuanPointsView = ({int? balance, int pending, List<BuanPendingItem> items});

/// Ortak BU'AN puanını ([BuanPointsStore]) dinleyerek çizer: puan başka sayfada ya da kendiliğinden tazelenince bu
/// parça da aynı sayıya geçer. Açılışta ve [refreshKey] değişince (ör. ana sayfa akışı yeniden geldi, aşağı çekip
/// yenilendi) puan [maxAge]'den eskiyse yeniden okunur. Depo kayıtlı değilse (widget testi) `null` / 0 ile çizer.
class BuanPointsBuilder extends StatefulWidget {
  const BuanPointsBuilder({super.key, required this.builder, this.refreshKey, this.maxAge = const Duration(seconds: 10)});

  final Widget Function(BuildContext context, BuanPointsView points) builder;
  final Object? refreshKey;
  final Duration maxAge;

  @override
  State<BuanPointsBuilder> createState() => _BuanPointsBuilderState();
}

class _BuanPointsBuilderState extends State<BuanPointsBuilder> {
  final BuanPointsStore? _store = BuanPointsStore.shared;

  @override
  void initState() {
    super.initState();
    _store?.addListener(_changed);
    _refresh();
  }

  @override
  void didUpdateWidget(BuanPointsBuilder old) {
    super.didUpdateWidget(old);
    if (!identical(old.refreshKey, widget.refreshKey)) _refresh();
  }

  void _refresh() {
    final store = _store;
    if (store != null) unawaited(store.refreshIfStale(maxAge: widget.maxAge));
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _store?.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = _store;
    return widget.builder(
      context,
      store == null
          ? (balance: null, pending: 0, items: const <BuanPendingItem>[])
          : (balance: store.balance, pending: store.pending, items: store.pendingItems),
    );
  }
}
