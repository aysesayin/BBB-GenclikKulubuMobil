import '../../core/di/locator.dart';
import '../../data/repositories/content_repository.dart';

/// Ekranlara eklenen içerik blokları (SSS bölümü, banner, haber, popup) isteğe bağlıdır: depo kayıtlı değilse
/// (ör. tek ekranı kuran testler) blok çizilmez, ev sahibi ekran etkilenmez.
ContentRepository? optionalContentRepository() => sl.isRegistered<ContentRepository>() ? sl<ContentRepository>() : null;
