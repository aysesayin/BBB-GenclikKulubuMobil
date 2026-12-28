import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:provider/provider.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/haptics.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/buan/buan_league.dart';
import '../../../../l10n/l10n.dart';
import '../view_model/league_view_model.dart';

/// İlçe seçeneğinin görünen adı: sitenin "Bursa dışı" kodu yerelleştirilir.
String leagueDistrictName(AppLocalizations l, BuanDistrict d) => LeagueViewModel.isOutsideBursa(d.id) ? l.buanLeagueOutsideBursa : d.name;

/// İlçe seçim sayfası (alttan); seçilen ilçenin kodu, vazgeçilirse null.
Future<String?> pickLeagueDistrict(BuildContext context, List<BuanDistrict> districts, String? selected) => AppSheet.show<String>(
  context,
  builder: (ctx) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Semantics(
        header: true,
        child: Text(ctx.l10n.buanLeagueDistrictPick, style: AppTypography.display(24, color: ctx.palette.ink)),
      ),
      const SizedBox(height: 8),
      for (final d in districts)
        ListTile(
          contentPadding: EdgeInsets.zero,
          minTileHeight: 48,
          title: Text(
            leagueDistrictName(ctx.l10n, d),
            style: AppTypography.body(15, weight: FontWeight.w800, color: ctx.palette.ink),
          ),
          trailing: d.id == selected ? AppIcon(AppIcons.check, size: 20, color: ctx.palette.teal, strokeWidth: 2.6) : null,
          selected: d.id == selected,
          onTap: () {
            Haptics.selection();
            Navigator.of(ctx).pop(d.id);
          },
        ),
    ],
  ),
);

/// Sayfadaki kartların ortak zemini.
class _Card extends StatelessWidget {
  const _Card({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.fromLTRB(20, 14, 20, 0),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(color: context.palette.sf, borderRadius: BorderRadius.circular(AppRadii.card)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
  );
}

class _Title extends StatelessWidget {
  const _Title(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      text,
      style: AppTypography.body(17, weight: FontWeight.w900, color: context.palette.ink),
    ),
  );
}

class _Note extends StatelessWidget {
  const _Note(this.text, {this.color});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Text(
      text,
      style: AppTypography.body(13, weight: FontWeight.w600, color: color ?? context.palette.mut),
    ),
  );
}

/// Katılamayan kişiye bilgi (veli onayı gerekli ya da lig dışı).
class LeagueNoticeCard extends StatelessWidget {
  const LeagueNoticeCard({super.key, required this.join});

  final BuanLeagueJoin join;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final parent = join == BuanLeagueJoin.parentRequired;
    return _Card(
      children: [
        _Title(parent ? l.buanLeagueParentTitle : l.buanLeagueIneligibleTitle),
        _Note(parent ? l.buanLeagueParentMessage : l.buanLeagueIneligibleMessage),
      ],
    );
  }
}

/// İlçe düğmesi: seçili ilçe ya da "İlçe seç".
class LeagueDistrictField extends StatelessWidget {
  const LeagueDistrictField({super.key, required this.districts, required this.selected, required this.onPicked, this.enabled = true});

  final List<BuanDistrict> districts;
  final String? selected;
  final ValueChanged<String> onPicked;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final current = districts.where((d) => d.id == selected).firstOrNull;
    final label = current == null ? l.buanLeagueDistrictPick : leagueDistrictName(l, current);
    return Pressable(
      onTap: !enabled
          ? null
          : () async {
              final id = await pickLeagueDistrict(context, districts, selected);
              if (id != null) onPicked(id);
            },
      borderRadius: BorderRadius.circular(AppRadii.md),
      semanticLabel: '${l.buanLeagueDistrictLabel}: $label',
      child: ExcludeSemantics(
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: p.bg,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadii.md),
              side: BorderSide(color: p.line, width: 1.5),
            ),
          ),
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: AppTypography.body(15, weight: FontWeight.w800, color: current == null || !enabled ? p.mut : p.ink),
                  ),
                ),
                if (enabled) AppIcon(AppIcons.chevronDown, size: 16, color: p.ink, strokeWidth: 2.6),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "Lige katıl" penceresi (alttan), durum kartındaki düğmeden açılır.
Future<void> openLeagueJoin(BuildContext context, LeagueViewModel vm, BuanLeague league) => AppSheet.show<void>(
  context,
  builder: (_) => ChangeNotifierProvider.value(value: vm, child: LeagueJoinForm(league: league)),
);

/// Katılmayan kişi: açık rıza + ilçe ile lige katılır; katılınca pencere kapanır.
class LeagueJoinForm extends StatefulWidget {
  const LeagueJoinForm({super.key, required this.league});

  final BuanLeague league;

  @override
  State<LeagueJoinForm> createState() => _LeagueJoinFormState();
}

class _LeagueJoinFormState extends State<LeagueJoinForm> {
  late String? _district = widget.league.districtId;
  bool _consent = false;
  String? _error;

  Future<void> _submit() async {
    final l = context.l10n;
    final district = _district;
    if (district == null) return setState(() => _error = l.buanLeagueJoinDistrictRequired);
    if (!_consent) return setState(() => _error = l.buanLeagueJoinConsentRequired);
    setState(() => _error = null);
    // Katılınca pencere kapanır ve odak kaybolur: sonuç ekran okuyucuya söylenir (WCAG 4.1.3). Form o an ağaçtan
    // çıkmış olabileceği için görünüm baştan alınır.
    final view = View.of(context);
    final dir = Directionality.of(context);
    final joined = l.a11yBuanLeagueJoined;
    final e = await context.read<LeagueViewModel>().join(district);
    if (e == null) {
      if (mounted) Navigator.of(context).pop();
      await SemanticsService.sendAnnouncement(view, joined, dir);
    } else if (mounted) {
      setState(() => _error = errorMessageOf(context, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final vm = context.watch<LeagueViewModel>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(l.buanLeagueJoinTitle, style: AppTypography.display(24, color: p.ink)),
        ),
        _Note(l.buanLeagueJoinMessage),
        const SizedBox(height: 14),
        Text(
          l.buanLeagueDistrictLabel,
          style: AppTypography.body(13, weight: FontWeight.w900, color: p.ink),
        ),
        const SizedBox(height: 6),
        LeagueDistrictField(
          districts: widget.league.districts,
          selected: _district,
          onPicked: (id) => setState(() {
            _district = id;
            _error = null;
          }),
        ),
        _Note(l.buanLeagueDistrictHint),
        const SizedBox(height: 8),
        MergeSemantics(
          child: Pressable(
            onTap: () => setState(() {
              _consent = !_consent;
              _error = null;
            }),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Checkbox(
                    value: _consent,
                    activeColor: p.teal,
                    onChanged: (v) => setState(() {
                      _consent = v ?? false;
                      _error = null;
                    }),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        l.buanLeagueJoinConsent,
                        style: AppTypography.body(14, weight: FontWeight.w700, color: p.ink),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (_error case final e?) Semantics(liveRegion: true, child: _Note(e, color: p.errorText)),
        const SizedBox(height: 12),
        AppButton.buan(label: l.buanLeagueJoinCta, busy: vm.busy, onPressed: vm.busy ? null : _submit),
      ],
    );
  }
}

/// Katılan kişi (canlı): ilçesi (ayda bir değişir) ve ligden ayrılma.
class LeagueMembershipCard extends StatefulWidget {
  const LeagueMembershipCard({super.key, required this.league});

  final BuanLeague league;

  @override
  State<LeagueMembershipCard> createState() => _LeagueMembershipCardState();
}

class _LeagueMembershipCardState extends State<LeagueMembershipCard> {
  late String? _district = widget.league.districtId;
  String? _error;

  @override
  void didUpdateWidget(LeagueMembershipCard old) {
    super.didUpdateWidget(old);
    if (old.league.districtId != widget.league.districtId) _district = widget.league.districtId;
  }

  Future<void> _run(Future<AppException?> Function() call) async {
    setState(() => _error = null);
    final e = await call();
    if (e != null && mounted) setState(() => _error = errorMessageOf(context, e));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final vm = context.watch<LeagueViewModel>();
    final changeable = vm.districtChangeable;
    final next = widget.league.districtChangeAt;
    final locale = Localizations.localeOf(context).languageCode;
    final district = _district;
    return _Card(
      children: [
        _Title(l.buanLeagueSettingsTitle),
        _Note(l.buanLeagueSettingsMessage),
        const SizedBox(height: 14),
        Text(
          l.buanLeagueDistrictLabel,
          style: AppTypography.body(13, weight: FontWeight.w900, color: p.ink),
        ),
        const SizedBox(height: 6),
        LeagueDistrictField(
          districts: widget.league.districts,
          selected: district,
          enabled: changeable && !vm.busy,
          onPicked: (id) => setState(() => _district = id),
        ),
        if (next != null) _Note(l.buanLeagueDistrictNext(Fmt.fullDate(next, locale))),
        if (_error case final e?) Semantics(liveRegion: true, child: _Note(e, color: p.errorText)),
        if (changeable) ...[
          const SizedBox(height: 12),
          AppButton.outline(
            label: l.buanLeagueDistrictSave,
            busy: vm.busy,
            onPressed: vm.busy || district == null || district == widget.league.districtId ? null : () => _run(() => vm.join(district)),
          ),
        ],
        const SizedBox(height: 8),
        AppButton.text(label: l.buanLeagueLeave, onPressed: vm.busy ? null : () => _run(vm.leave)),
      ],
    );
  }
}
