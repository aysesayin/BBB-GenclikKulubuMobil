import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/di/locator.dart';
import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/gift_market_flag.dart';
import '../../../../core/router/routes.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/repositories/buan_repository.dart';
import '../../../../l10n/l10n.dart';

/// Canlıda BU'AN ekranındaki Hediye Pazarı / Hediyelerim girişi; pazar kapalıysa (`hediye-pazari` etkin değil) çizilmez.
/// Yalnız BU'AN sekme şeridi çizilmediğinde kullanılır; şerit varken pazar Pazar sekmesinden, Hediyelerim pazar
/// sayfasından açılır.
class GiftMarketEntry extends StatefulWidget {
  const GiftMarketEntry({super.key, this.padding = const EdgeInsets.only(top: 16)});

  final EdgeInsets padding;

  @override
  State<GiftMarketEntry> createState() => _GiftMarketEntryState();
}

class _GiftMarketEntryState extends State<GiftMarketEntry> {
  @override
  void initState() {
    super.initState();
    if (ApiConfig.isLive) sl<BuanRepository>().giftMarketEnabled();
  }

  @override
  Widget build(BuildContext context) {
    if (!ApiConfig.isLive) return const SizedBox.shrink();
    final l = context.l10n;
    return ValueListenableBuilder<bool>(
      valueListenable: GiftMarketFlag.enabled,
      builder: (context, on, _) => !on
          ? const SizedBox.shrink()
          : Padding(
              padding: widget.padding,
              child: Row(
                children: [
                  Expanded(
                    child: AppButton.buan(
                      label: l.buanGiftMarket,
                      size: AppButtonSize.medium,
                      onPressed: () => context.push(Routes.market),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: AppButton.outline(label: l.buanMyGifts, onPressed: () => context.push(Routes.myGifts)),
                  ),
                ],
              ),
            ),
    );
  }
}
