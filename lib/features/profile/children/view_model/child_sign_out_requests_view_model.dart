import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../core/base/base_view_model.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../data/models/profile/child_management.dart';
import '../../../../data/repositories/child_management_repository.dart';

/// Kartın bir satırı: hangi çocuğun hangi isteği.
@immutable
class ChildSignOutRow {
  const ChildSignOutRow({required this.childId, required this.childName, required this.request});

  final String childId, childName;
  final ChildPendingSignOut request;
}

/// Bekleyen "profilden çıkmak istiyorum" istekleri (sözleşme §6.2; sitede `CocukCikisIstekleri.vue`): Çocuk
/// İşlemleri'nde bütün çocuklar için, çocuğun ekranında yalnız o çocuk için. Okunamayan çocuk sessizce atlanır
/// (sitedeki gibi). Ekran açıkken [ChildSignOutRequestsViewModel.pollEvery]'de bir ve uygulama öne dönünce tazelenir.
class ChildSignOutRequestsViewModel extends BaseViewModel {
  ChildSignOutRequestsViewModel(this._repo, {List<({String id, String name})> children = const []}) : _children = children;

  final ChildManagementRepository _repo;
  List<({String id, String name})> _children;

  /// Sitedeki `YOKLAMA_MS`.
  static const pollEvery = Duration(seconds: 10);

  List<ChildSignOutRow> _rows = const [];
  List<ChildSignOutRow> get rows => _rows;

  String? _approvingId;
  String? get approvingId => _approvingId;

  int _generation = 0;

  /// Çocuk listesi değişti: istekler yeniden okunur.
  void setChildren(List<({String id, String name})> children) {
    final same = listEquals(children, _children);
    if (same) return;
    _children = children;
    unawaited(load());
  }

  Future<void> load() async {
    final gen = ++_generation;
    final children = _children;
    final results = await Future.wait([for (final c in children) _repo.signOutRequests(c.id)]);
    if (isDisposed || gen != _generation) return;
    _rows = [
      for (var i = 0; i < children.length; i++)
        if (results[i] case Success(:final data))
          for (final r in data) ChildSignOutRow(childId: children[i].id, childName: children[i].name, request: r),
    ];
    notify();
  }

  /// Onaylar; başarıda satır düşer. Hata → liste yeniden okunur, hata döner.
  Future<AppException?> approve(ChildSignOutRow row) async {
    if (_approvingId != null) return null;
    _approvingId = row.request.id;
    notify();
    final r = await _repo.approveSignOut(row.childId, row.request.id);
    _approvingId = null;
    if (isDisposed) return null;
    switch (r) {
      case Success():
        _rows = [..._rows.where((x) => x.request.id != row.request.id)];
        notify();
        return null;
      case Failure(:final error):
        notify();
        await load();
        return error;
    }
  }
}
