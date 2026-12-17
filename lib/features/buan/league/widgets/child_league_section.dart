import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/a11y.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/buan/buan_league.dart';
import '../../../../l10n/l10n.dart';
import '../view_model/child_league_view_model.dart';
import 'league_join.dart';

/// Veli bölümü: her çocuk için lig durumu; onay + ilçeyle lige al ya da ligden çıkar. Yalnız çocuğu olan ve lig açıkken
/// görünür ([ChildLeagueViewModel.visible]).
class ChildLeagueSection extends StatelessWidget {
  const ChildLeagueSection({super.key, required this.league});

  final BuanLeague league;

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ChildLeagueViewModel>();
    if (!vm.visible || !league.enabled) return const SizedBox.shrink();
    final p = context.palette;
    final l = context.l10n;
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 14, 20, 0),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: p.sf, borderRadius: BorderRadius.circular(AppRadii.card)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              l.lgcTitle,
              style: AppTypography.body(17, weight: FontWeight.w900, color: p.ink),
            ),
          ),
          _Note(l.lgcMessage),
          for (final c in vm.children) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Divider(height: 1, color: p.line),
            ),
            _ChildRow(key: ValueKey(c.childId), child: c, districts: league.districts),
          ],
        ],
      ),
    );
  }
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

class _ChildRow extends StatefulWidget {
  const _ChildRow({super.key, required this.child, required this.districts});

  final BuanChildLeague child;
  final List<BuanDistrict> districts;

  @override
  State<_ChildRow> createState() => _ChildRowState();
}

class _ChildRowState extends State<_ChildRow> {
  late String? _district = widget.child.districtId;
  bool _consent = false;
  String? _error;

  String _message(AppException e) {
    final l = context.l10n;
    return switch (e.code) {
      'buan.ilce_degisim_siniri' => l.lgcDistrictLimit,
      'buan.cocuk_hesabi_yok' => l.lgcNoAccount,
      'buan.cocuk_yetiskin' => l.lgcAdult,
      _ => errorMessageOf(context, e),
    };
  }

  /// [done]: başarıda ekran okuyucuya söylenen yeni durum; form kalkıp odak kaybolduğu için (WCAG 4.1.3).
  Future<void> _run(Future<AppException?> Function() call, {required String done}) async {
    setState(() => _error = null);
    final e = await call();
    if (!mounted) return;
    setState(() {
      _error = e == null ? null : _message(e);
      if (e == null) _consent = false;
    });
    if (e == null) context.announce(done);
  }

  void _join(ChildLeagueViewModel vm) {
    final l = context.l10n;
    final district = _district;
    if (district == null) return setState(() => _error = l.lgcDistrictRequired);
    if (!_consent) return setState(() => _error = l.lgcConsentRequired);
    _run(() => vm.join(widget.child.childId, district), done: '${widget.child.name}: ${l.lgcJoined}');
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final vm = context.watch<ChildLeagueViewModel>();
    final c = widget.child;
    final busy = vm.busyId == c.childId;
    final locked = vm.busyId != null;
    final district = widget.districts.where((d) => d.id == c.districtId).firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                c.name,
                style: AppTypography.body(15, weight: FontWeight.w800, color: p.ink),
              ),
            ),
            const SizedBox(width: 8),
            TagBadge(
              label: c.joined ? l.lgcJoined : l.lgcNotJoined,
              background: c.joined ? p.successSoft : p.sf2,
              foreground: c.joined ? p.successText : p.mut,
              fontSize: 12,
            ),
          ],
        ),
        if (!c.hasAccount)
          _Note(l.lgcNoAccount)
        else if (c.adult)
          _Note(l.lgcAdult)
        else if (c.joined) ...[
          if (district != null) _Note(l.lgcDistrict(leagueDistrictName(l, district))),
          if (_error case final e?) Semantics(liveRegion: true, child: _Note(e, color: p.errorText)),
          const SizedBox(height: 6),
          AppButton.text(
            label: l.lgcRemove,
            busy: busy,
            onPressed: locked ? null : () => _run(() => vm.leave(c.childId), done: '${c.name}: ${l.lgcNotJoined}'),
          ),
        ] else ...[
          const SizedBox(height: 10),
          LeagueDistrictField(
            districts: widget.districts,
            selected: _district,
            enabled: !locked,
            onPicked: (id) => setState(() {
              _district = id;
              _error = null;
            }),
          ),
          const SizedBox(height: 4),
          MergeSemantics(
            child: Pressable(
              onTap: locked ? null : () => setState(() => _consent = !_consent),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Checkbox(value: _consent, activeColor: p.teal, onChanged: locked ? null : (v) => setState(() => _consent = v ?? false)),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        l.lgcConsent(c.name),
                        style: AppTypography.body(14, weight: FontWeight.w700, color: p.ink),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_error case final e?) Semantics(liveRegion: true, child: _Note(e, color: p.errorText)),
          const SizedBox(height: 8),
          AppButton.buan(label: l.lgcAdd, busy: busy, onPressed: locked ? null : () => _join(vm)),
        ],
      ],
    );
  }
}
