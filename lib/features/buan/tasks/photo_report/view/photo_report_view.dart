import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../../../../core/base/base_view.dart';
import '../../../../../core/di/locator.dart';
import '../../../../../core/router/routes.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../../../core/utils/formatters.dart';
import '../../../../../core/widgets/widgets.dart';
import '../../../../../data/models/buan_tasks/photo_report.dart';
import '../../../../../data/repositories/buan_tasks_repository.dart';
import '../../../../../l10n/l10n.dart';
import '../view_model/location_reader.dart';
import '../view_model/photo_bytes.dart';
import '../view_model/photo_report_view_model.dart';
import '../widgets/photo_report_parts.dart';
import '../widgets/photo_report_texts.dart';
import '../widgets/utf16_length_limiter.dart';

/// E12 · Çek Kazan (Güzellik / Sorun) ve Fikrin ile Kazan. Rota `?gorev=<kod>` o görevin sekmesini açar (mock'ta
/// `?tur=idea`). Canlıda fikir / fotoğraf görevi yoksa sayfa açık durmaz (geri döner ya da BU'AN'a gider).
class PhotoReportView extends StatelessWidget {
  const PhotoReportView({super.key, this.initialTypeId, this.initialKind, this.pickImage, this.locate});

  /// Açılışta seçili tür: canlıda görev kodu, mock'ta tür kimliği (ör. `idea` → Fikir sekmesi).
  final String? initialTypeId;

  /// Kimlik eşleşmezse açılacak tür (`idea` → ilk fikir sekmesi).
  final String? initialKind;

  /// Fotoğraf seçici (testte sahte); varsayılan `image_picker`.
  final Future<Uint8List?> Function(ImageSource source)? pickImage;

  /// Konum okuyucu (testte sahte); varsayılan Geolocator.
  final Future<GeoPoint?> Function()? locate;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => PhotoReportViewModel(
      sl<PhotoReportRepository>(),
      locate: locate ?? readCurrentLocation,
      initialTypeId: initialTypeId,
      initialKind: initialKind,
    )..load(),
    child: _Body(pickImage: pickImage ?? _pickWithImagePicker),
  );
}

/// Kamera / galeri: en uzun kenar 2048 px, `imageQuality` ile JPEG (HEIC gönderilmez); tam metadata istenmez.
Future<Uint8List?> _pickWithImagePicker(ImageSource source) async {
  final x = await ImagePicker().pickImage(source: source, maxWidth: 2048, maxHeight: 2048, imageQuality: 85, requestFullMetadata: false);
  return x?.readAsBytes();
}

class _Body extends StatefulWidget {
  const _Body({required this.pickImage});

  final Future<Uint8List?> Function(ImageSource source) pickImage;

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  late final PhotoReportViewModel _vm = context.read<PhotoReportViewModel>();
  final _note = TextEditingController();

  @override
  void initState() {
    super.initState();
    _vm.addListener(_onVm);
  }

  void _onVm() {
    if (!mounted) return;
    if (_vm.error case final e?) {
      _vm.clearError();
      _snack(reportErrorMessage(context.l10n, e));
    }
  }

  void _snack(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _pick(ImageSource source) async {
    final l = context.l10n;
    try {
      final raw = await widget.pickImage(source);
      if (raw == null) return;
      final (photo, problem) = await preparePhoto(raw);
      if (!mounted) return;
      if (photo == null) {
        _snack(photoProblemText(l, problem ?? PhotoProblem.format));
        return;
      }
      _vm.setPhoto(photo.bytes, photo.name, mime: photo.mime);
    } on Object {
      if (mounted) _snack(l.taskPhotoPickError);
    }
  }

  Future<void> _submit() async {
    final reward = _vm.type?.reward ?? 0;
    FocusScope.of(context).unfocus();
    final created = await _vm.submit();
    if (created == null || !mounted) return;
    _note.clear();
    final l = context.l10n;
    await AppSheet.show<void>(
      context,
      builder: (ctx) => Column(
        children: [
          const Mascot(mood: MascotMood.happy, size: 96),
          const SizedBox(height: 12),
          Semantics(
            header: true,
            child: Text(
              l.taskPhotoSentTitle,
              textAlign: TextAlign.center,
              style: AppTypography.display(24, color: ctx.palette.ink),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            l.taskPhotoSentBody(l.buanAmount(Fmt.number(reward))),
            textAlign: TextAlign.center,
            style: AppTypography.body(15, color: ctx.palette.mut, height: 1.4),
          ),
          const SizedBox(height: 20),
          AppButton(label: l.commonDone, onPressed: () => Navigator.of(ctx).pop()),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _vm.removeListener(_onVm);
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<PhotoReportViewModel>();
    final l = context.l10n;
    return LeaveWhenUnavailable(
      unavailable: vm.unavailable,
      fallback: Routes.buan,
      child: Scaffold(
        body: ViewStateBuilder<List<PhotoReportType>>(
          state: vm.state,
          onRetry: vm.load,
          skeleton: (_) => const _Skeleton(),
          empty: (_) => Column(
            children: [
              AppBackHeader(title: l.taskPhotoTitle),
              Expanded(
                child: EmptyState(title: l.emptyTitle, message: l.taskPhotoMineEmpty),
              ),
            ],
          ),
          builder: (context, types, {required offline}) => Column(
            children: [
              Expanded(
                child: _Form(vm: vm, types: types, note: _note, offline: offline, onPick: _pick),
              ),
              if (vm.type?.open ?? false)
                Container(
                  color: context.palette.bg,
                  padding: EdgeInsets.fromLTRB(20, 12, 20, 30 + MediaQuery.paddingOf(context).bottom),
                  child: AppButton(label: l.taskPhotoSubmit, busy: vm.submitting, onPressed: vm.canSubmit ? _submit : null),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Form extends StatelessWidget {
  const _Form({required this.vm, required this.types, required this.note, required this.offline, required this.onPick});

  final PhotoReportViewModel vm;
  final List<PhotoReportType> types;
  final TextEditingController note;
  final bool offline;
  final Future<void> Function(ImageSource) onPick;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final locale = Localizations.localeOf(context).languageCode;
    final t = vm.type!;
    final idea = !t.requiresPhoto;
    final closed = reportClosedText(l, t, locale: locale);
    final editable = t.open && !vm.submitting;
    final tiles = [p.tile6, p.tile3, p.tile4, p.tile2];
    final min = vm.minTextLength, max = vm.maxTextLength;
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        AppBackHeader(
          title: idea ? l.taskIdeaTitle : l.taskPhotoTitle,
          trailing: [BuanPointsBadge(points: t.reward, height: 32)],
        ),
        if (offline) const OfflineBanner(),
        if (types.length > 1)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: SegmentedTabs(labels: [for (final x in types) reportTabLabel(l, x, types)], index: vm.typeIndex, onChanged: vm.selectType),
          ),
        // Sekme birden çok görevden kuruluyorsa görevin kendi adı (kampanya) da görünür.
        if (types.length > 1 && reportTabLabel(l, t, types) != t.label && t.label.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: Semantics(
              header: true,
              child: Text(t.label, style: AppTypography.body(15, weight: FontWeight.w900, color: p.ink)),
            ),
          ),
        if (closed != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: _ClosedNote(text: closed),
          ),
        if (!idea) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
            child: PhotoStage(
              photo: vm.photo,
              issue: isIssueType(t),
              onCamera: editable ? () => onPick(ImageSource.camera) : null,
              onGallery: editable ? () => onPick(ImageSource.gallery) : null,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
            child: LocationConsentRow(
              value: vm.shareLocation,
              status: vm.locationStatus,
              onChanged: editable ? vm.setShareLocation : null,
            ),
          ),
        ],
        if (t.categories.length > 1)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text(l.taskReportTopicLabel, style: AppTypography.body(14, weight: FontWeight.w900, color: p.ink)),
                ),
                const SizedBox(height: 8),
                _TopicPills(
                  editable: editable,
                  // Değiştirilemezken çipler düğme gibi okunmaz, odak almaz; yalnız seçili konu söylenir (WCAG 4.1.2).
                  selectedLabel: [
                    for (final c in t.categories)
                      if (c.id == vm.categoryId) l.taskReportTopicFixed(reportTopicLabel(l, c.id, label: c.label)),
                  ].firstOrNull,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final c in t.categories)
                        FilterPill(
                          label: reportTopicLabel(l, c.id, label: c.label),
                          selected: c.id == vm.categoryId,
                          onTap: () => vm.selectCategory(c.id),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          )
        else if (t.categories.length == 1)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
            child: Text(
              l.taskReportTopicFixed(reportTopicLabel(l, t.categories.single.id, label: t.categories.single.label)),
              style: AppTypography.body(14, weight: FontWeight.w800, color: p.ink),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
          child: AppTextField(
            label: idea
                ? l.taskIdeaNoteLabel
                : min > 0
                ? l.taskPhotoNoteRequiredLabel
                : l.taskPhotoNoteLabel,
            hint: idea ? l.taskIdeaNoteHint : l.taskPhotoNoteHint,
            controller: note,
            maxLines: 4,
            enabled: editable,
            onChanged: vm.setNote,
            // Sınır sunucu ve görünüm modeliyle aynı birimde (UTF-16): emojili metinde "Gönder" nedensiz kapanmaz.
            inputFormatters: [Utf16LengthLimiter(max)],
            textInputAction: TextInputAction.newline,
            keyboardType: TextInputType.multiline,
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: min > 0 ? Text(l.taskReportTextLimits(min, max), style: AppTypography.body(12, color: p.mut)) : const SizedBox.shrink(),
              ),
              const SizedBox(width: 12),
              ValueListenableBuilder(
                valueListenable: note,
                builder: (_, v, _) => Text('${v.text.length}/$max', style: AppTypography.body(12, weight: FontWeight.w800, color: p.mut)),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(l.taskPhotoMine, style: AppTypography.display(19, color: p.ink)),
              ),
              const SizedBox(height: 12),
              if (vm.mine.isEmpty)
                Text(l.taskPhotoMineEmpty, style: AppTypography.body(14, color: p.mut))
              else
                for (var i = 0; i < vm.mine.length; i++) ...[
                  if (i > 0) const SizedBox(height: 8),
                  PhotoReportRow(report: vm.mine[i], tile: tiles[i % tiles.length], imageUrl: vm.previewOf(vm.mine[i])),
                ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Sekme gönderime kapalı: neden (onay bekleyen gönderi, hak doldu, yaş).
class _ClosedNote extends StatelessWidget {
  const _ClosedNote({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      liveRegion: true,
      container: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(color: p.yelS, borderRadius: BorderRadius.circular(16)),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppIcon(AppIcons.clock, size: 18, color: p.warningText, strokeWidth: 2.6),
            const SizedBox(width: 10),
            Expanded(
              child: Text(text, style: AppTypography.body(13, weight: FontWeight.w800, height: 1.4, color: p.ink)),
            ),
          ],
        ),
      ),
    );
  }
}

class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) => Shimmer(
    child: ListView(
      padding: EdgeInsets.fromLTRB(20, MediaQuery.paddingOf(context).top + 64, 20, 0),
      children: const [
        SkeletonBox(height: 48, radius: 18),
        SizedBox(height: 14),
        SkeletonBox(height: 220, radius: 24),
        SizedBox(height: 14),
        SkeletonBox(width: 220, height: 40, radius: 20),
        SizedBox(height: 12),
        SkeletonBox(height: 110, radius: 16),
      ],
    ),
  );
}

/// Konu çipleri; [editable] değilse dokunma, odak ve düğme anlamı kapalı (FilterPill'in pasif hâli yok).
class _TopicPills extends StatelessWidget {
  const _TopicPills({required this.editable, required this.selectedLabel, required this.child});

  final bool editable;
  final String? selectedLabel;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (editable) return child;
    final still = ExcludeSemantics(child: ExcludeFocus(child: IgnorePointer(child: child)));
    return selectedLabel == null ? still : Semantics(label: selectedLabel, child: still);
  }
}
