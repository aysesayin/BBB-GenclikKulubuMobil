import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/base/base_view.dart';
import '../../../../core/di/locator.dart';
import '../../../../core/network/api_endpoints.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/profile/user_document.dart';
import '../../../../data/repositories/profile_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/document_picker.dart';
import '../../widgets/list_skeleton.dart';
import '../../widgets/profile_ui.dart';
import '../document_opener.dart';
import '../view_model/documents_view_model.dart';

/// "Belgelerim": başvurularda istenen belgeler (ör. veli izin belgesi). Belge kişiye bağlanır; sahibi (kişinin
/// kendisi ya da çocuk) ve türü doğru seçilmeli. Yeni belge kısa bir taramadan sonra geçerli olur.
/// [ownerId] / [type]: başvuru ekranından gelince seçili gelir.
class DocumentsView extends StatelessWidget {
  const DocumentsView({super.key, this.ownerId, this.type});

  final String? ownerId, type;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => DocumentsViewModel(sl<ProfileRepository>(), ownerId: ownerId, type: type)..load(),
    child: const _Body(),
  );
}

String documentTypeLabel(AppLocalizations l, String? type) => switch (type) {
  null => l.profileDocTypeGeneral,
  DocumentTypes.parentConsent => l.profileDocTypeParentConsent,
  final other => other,
};

class _Body extends StatelessWidget {
  const _Body();

  Future<void> _upload(BuildContext context, DocumentsViewModel vm) async {
    final error = await vm.upload();
    if (!context.mounted) return;
    showProfileSnack(context, error == null ? context.l10n.profileDocUploaded : errorMessageOf(context, error));
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<DocumentsViewModel>();
    final l = context.l10n;
    final p = context.palette;
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppBackHeader(title: l.profileDocsTitle),
          Expanded(
            child: ViewStateBuilder<List<UserDocument>>(
              state: vm.state,
              onRetry: vm.load,
              skeleton: (_) => const ProfileListSkeleton(blocks: [76, 76, 280]),
              builder: (context, docs, {required offline}) => RefreshIndicator(
                onRefresh: vm.load,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.only(bottom: 32),
                  children: [
                    if (offline) const OfflineBanner(),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
                      child: Text(l.profileDocsIntro, style: AppTypography.body(14, color: p.mut)),
                    ),
                    const SizedBox(height: 12),
                    if (docs.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Text(l.profileDocsEmpty, style: AppTypography.body(14, color: p.mut)),
                      )
                    else
                      DividedCard(children: [for (final d in docs) _DocumentRow(doc: d)]),
                    _UploadCard(vm: vm, onUpload: () => _upload(context, vm)),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DocumentRow extends StatelessWidget {
  const _DocumentRow({required this.doc});

  final UserDocument doc;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final (label, icon, bg, fg) = switch (doc.state) {
      DocumentState.active => (l.profileDocActive, AppIcons.check, p.grnS, p.grnT),
      DocumentState.uploading || DocumentState.scanning => (l.profileDocScanning, AppIcons.clock, p.yelS, p.warningText),
      DocumentState.rejected => (l.profileDocRejected, AppIcons.close, p.pinkS, p.pinkT),
      DocumentState.expired => (l.profileDocExpired, AppIcons.lock, p.sf2, p.mut),
      DocumentState.deleted || DocumentState.unknown => (l.profileDocUnknown, AppIcons.info, p.sf2, p.mut),
    };
    final date = ProfileFmt.dayMonthYear(doc.createdAt, Localizations.localeOf(context).languageCode);
    final row = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: TitleSubtitle(title: doc.fileName, subtitle: '${documentTypeLabel(l, doc.type)} · $date', titleSize: 14),
          ),
          const SizedBox(width: 12),
          StatusPill(label: label, icon: icon, background: bg, foreground: fg, fontSize: 11),
        ],
      ),
    );
    // Canlıda taramadan geçmiş belge açılabilir (`dosya/{id}`); taranan/reddedilen belgenin adresi istenmez.
    if (!ApiConfig.isLive || doc.state != DocumentState.active) return row;
    return Pressable(
      onTap: () => openUserDocument(context, doc.id),
      child: Semantics(hint: l.hspDocumentOpen, child: row),
    );
  }
}

class _UploadCard extends StatelessWidget {
  const _UploadCard({required this.vm, required this.onUpload});

  final DocumentsViewModel vm;
  final VoidCallback onUpload;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final picked = vm.picked;
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 18, 20, 0),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: p.sf, borderRadius: BorderRadius.circular(AppRadii.card)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(header: true, child: Text(l.profileDocUploadTitle, style: AppTypography.display(20, color: p.ink))),
          const SizedBox(height: 12),
          // Etiket çip grubunun adı: ekran okuyucu grupta "Belge sahibi" bağlamını söyler (WCAG 1.3.1).
          Semantics(
            container: true,
            label: l.profileDocOwner,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ExcludeSemantics(child: Text(l.profileDocOwner, style: AppTypography.body(13, weight: FontWeight.w800, color: p.mut))),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilterPill(label: l.profileDocOwnerSelf, selected: vm.ownerId == null, onTap: () => vm.selectOwner(null)),
                    for (final c in vm.children)
                      FilterPill(label: c.displayName, selected: vm.ownerId == c.id, onTap: () => vm.selectOwner(c.id)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Semantics(
            container: true,
            label: l.profileDocType,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ExcludeSemantics(child: Text(l.profileDocType, style: AppTypography.body(13, weight: FontWeight.w800, color: p.mut))),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final t in DocumentTypes.all)
                      FilterPill(label: documentTypeLabel(l, t), selected: vm.type == t, onTap: () => vm.selectType(t)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          AppButton.outline(
            label: picked == null ? l.profileDocPick : picked.name,
            onPressed: vm.uploading ? null : () async => vm.pick(await pickDocument(context)),
          ),
          if (vm.tooLarge) ...[const SizedBox(height: 8), InlineAlert(l.profileDocTooLarge)],
          const SizedBox(height: 10),
          AppButton(label: l.profileDocUpload, busy: vm.uploading, onPressed: vm.canUpload ? onUpload : null),
          const SizedBox(height: 8),
          Text(l.profileDocNote, style: AppTypography.body(12, color: p.mut)),
        ],
      ),
    );
  }
}
