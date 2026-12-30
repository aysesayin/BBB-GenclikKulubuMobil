import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/content/slider_paths.dart';
import '../../../../core/di/locator.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/content/site_content.dart';
import '../../../../data/repositories/facility_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../../content/widgets/page_top_slider.dart';
import '../../../faq/widgets/faq_section.dart';
import '../../sports_school/view_model/sports_school_view_model.dart';
import '../../sports_school/widgets/sports_filter.dart';
import '../view_model/tennis_view_model.dart';
import '../widgets/tennis_list.dart';

/// H4 · Tenis (Keşfet sekmesi içinde; ana sayfadaki Tenis kısayolu, `Routes.tennis`): giriş kartı, kort / ders süzgeci,
/// tesis kartlarında programlar, SSS. Dönem süzgeci yok (tenis ürünlerini süzmez). Yaş seçicisi yalnız yaşa bağlı ürün varsa:
/// yaş grupları Spor Okulları kataloğundan gelir, katalog (5 istek) yalnız o zaman istenir.
class TennisView extends StatelessWidget {
  const TennisView({super.key});

  @override
  Widget build(BuildContext context) => MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => TennisViewModel(sl<FacilityRepository>())..load()),
          // Tembel: yalnız yaş seçicisi gerekince oluşturulur ve yüklenir.
          ChangeNotifierProvider(create: (_) => SportsSchoolViewModel(sl<FacilityRepository>())..load()),
        ],
        child: Scaffold(
          backgroundColor: context.palette.bg,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppBackHeader(title: context.l10n.svcSportsTabTennis, titleSize: 28),
              const Expanded(child: _Body()),
            ],
          ),
        ),
      );
}

class _Body extends StatelessWidget {
  const _Body();

  @override
  Widget build(BuildContext context) {
    final tennis = context.watch<TennisViewModel>();
    final byAge = tennis.hasAgeGroups ? context.watch<SportsSchoolViewModel>() : null;
    final ages = byAge?.ageGroups ?? const [];
    final ageId = ages.isEmpty ? null : byAge!.ageGroupId;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (ages.isNotEmpty) SportsFilterBar(vm: byAge!, showTerm: false, ages: ages),
        Expanded(
          child: RefreshIndicator(
            onRefresh: tennis.load,
            child: ListView(
              padding: EdgeInsets.only(bottom: AppSpacing.tabBarHeight + MediaQuery.paddingOf(context).bottom),
              children: [
                const PageTopSlider(SliderPaths.tennis),
                Padding(
                  padding: EdgeInsets.fromLTRB(20, ages.isNotEmpty ? 12 : 10, 20, 24),
                  child: TennisList(ageGroupId: ageId),
                ),
                const FaqSection(category: FaqCategory.tennis, padding: EdgeInsets.symmetric(horizontal: 20)),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
