import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// Firebase (FCM) ayarları derlemede `--dart-define` ile verilir; depoya `google-services.json` /
/// `GoogleService-Info.plist` girmez, test ve canlı Firebase projeleri derleme komutuyla seçilir. Örnek
/// (`--dart-define-from-file=push.prod.json`, dosya git dışı):
///
/// ```json
/// {
///   "FCM_PROJECT_ID": "genclik-kulubu",
///   "FCM_SENDER_ID": "1234567890",
///   "FCM_API_KEY_ANDROID": "AIza…",
///   "FCM_APP_ID_ANDROID": "1:1234567890:android:abc…",
///   "FCM_API_KEY_IOS": "AIza…",
///   "FCM_APP_ID_IOS": "1:1234567890:ios:def…",
///   "FCM_IOS_BUNDLE_ID": "com.bbb.genclikkulubu"
/// }
/// ```
///
/// Değerler Firebase konsolundaki uygulama ayarlarından alınır (gizli değildir; istemciye gömülür). Platformun
/// değerleri eksikse push kapalıdır: uygulama bildirimleri yalnız bildirim merkezinde gösterir.
abstract final class PushConfig {
  static const _projectId = String.fromEnvironment('FCM_PROJECT_ID');
  static const _senderId = String.fromEnvironment('FCM_SENDER_ID');
  static const _apiKeyAndroid = String.fromEnvironment('FCM_API_KEY_ANDROID');
  static const _appIdAndroid = String.fromEnvironment('FCM_APP_ID_ANDROID');
  static const _apiKeyIos = String.fromEnvironment('FCM_API_KEY_IOS');
  static const _appIdIos = String.fromEnvironment('FCM_APP_ID_IOS');
  static const _iosBundleId = String.fromEnvironment('FCM_IOS_BUNDLE_ID');

  /// Bu platform için Firebase ayarı; eksikse (ya da Android / iOS dışı) null.
  static FirebaseOptions? get options {
    if (kIsWeb || _projectId.isEmpty || _senderId.isEmpty) return null;
    return switch (defaultTargetPlatform) {
      TargetPlatform.android when _apiKeyAndroid.isNotEmpty && _appIdAndroid.isNotEmpty => const FirebaseOptions(
          apiKey: _apiKeyAndroid,
          appId: _appIdAndroid,
          messagingSenderId: _senderId,
          projectId: _projectId,
        ),
      TargetPlatform.iOS when _apiKeyIos.isNotEmpty && _appIdIos.isNotEmpty => FirebaseOptions(
          apiKey: _apiKeyIos,
          appId: _appIdIos,
          messagingSenderId: _senderId,
          projectId: _projectId,
          iosBundleId: _iosBundleId.isEmpty ? null : _iosBundleId,
        ),
      _ => null,
    };
  }

  static bool get isConfigured => options != null;
}
