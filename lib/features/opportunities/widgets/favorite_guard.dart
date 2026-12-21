import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../core/network/api_endpoints.dart';
import '../../../core/widgets/widgets.dart';

/// Fırsat kalbi. Canlıda favori hesaba yazılır (`POST favori`, oturum ister) → misafirde giriş duvarı (tesis kalbi
/// gibi); mock'ta favori duvarsız çalışır.
void guardFavorite(BuildContext context, VoidCallback action) =>
    ApiConfig.isLive ? unawaited(AuthGate.guard(context, action)) : action();
