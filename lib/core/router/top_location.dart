import 'package:go_router/go_router.dart';

/// Ekranda en üstte duran sayfanın adresi. go_router'da `push` / `pushReplacement` [RouteMatchList.uri]'yi
/// değiştirmez: itilen sayfa en üstteki [ImperativeRouteMatch]'tedir (sekme dalına itildiyse kabuğun içinde; bkz.
/// [RouteMatchList.lastOrNull]), adresi oradan okunur. `go` ile açılan sayfada [RouteMatchList.uri] ile aynıdır.
Uri topLocation(RouteMatchList config) {
  final top = config.lastOrNull;
  return top is ImperativeRouteMatch ? top.matches.uri : config.uri;
}
