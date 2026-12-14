import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../../theme/app_palette.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_typography.dart';

/// Uygulama öndeyken gelen push: sistem bildirimi yerine ekranın üstünde kısa bir şerit. Dokununca [onTap],
/// yukarı kaydırınca ya da süre dolunca kapanır. Aynı anda tek şerit; yenisi eskisinin yerini alır.
abstract final class PushBanner {
  static OverlayEntry? _current;

  static void show(OverlayState overlay, {required String title, String body = '', VoidCallback? onTap}) {
    hide();
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _PushBanner(
        title: title,
        body: body,
        onTap: onTap,
        onDone: () {
          if (_current == entry) _current = null;
          entry.remove();
        },
      ),
    );
    _current = entry;
    overlay.insert(entry);
    final text = body.isEmpty ? title : '$title. $body';
    SemanticsService.sendAnnouncement(View.of(overlay.context), text, Directionality.of(overlay.context));
  }

  static void hide() {
    final e = _current;
    _current = null;
    if (e != null && e.mounted) e.remove();
  }
}

class _PushBanner extends StatefulWidget {
  const _PushBanner({required this.title, required this.body, required this.onDone, this.onTap});

  final String title, body;
  final VoidCallback? onTap;
  final VoidCallback onDone;

  @override
  State<_PushBanner> createState() => _PushBannerState();
}

class _PushBannerState extends State<_PushBanner> with SingleTickerProviderStateMixin {
  static const _stay = Duration(seconds: 5);

  late final AnimationController _c = AnimationController(vsync: this, duration: AppDurations.toastIn);
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _c.forward();
    Future<void>.delayed(_stay, _close);
  }

  Future<void> _close() async {
    if (_closing || !mounted) return;
    _closing = true;
    await _c.reverse();
    if (mounted) widget.onDone();
  }

  void _tap() {
    widget.onTap?.call();
    _close();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final top = MediaQuery.paddingOf(context).top + 8;
    final reduce = MediaQuery.disableAnimationsOf(context);
    return Positioned(
      left: 12,
      right: 12,
      top: top,
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, child) {
          final t = reduce ? _c.value : Curves.easeOutCubic.transform(_c.value);
          return Opacity(
            opacity: _c.value,
            child: Transform.translate(offset: Offset(0, reduce ? 0 : -40 * (1 - t)), child: child),
          );
        },
        child: GestureDetector(
          onVerticalDragEnd: (d) {
            if ((d.primaryVelocity ?? 0) < 0) _close();
          },
          child: Material(
            color: p.sf,
            elevation: 6,
            shadowColor: p.ink.withValues(alpha: .25),
            borderRadius: BorderRadius.circular(18),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: _tap,
              child: Semantics(
                button: widget.onTap != null,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(color: p.tealS, borderRadius: BorderRadius.circular(12)),
                        child: Icon(Icons.notifications_rounded, size: 20, color: p.teal),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.cardTitle.copyWith(color: p.ink),
                            ),
                            if (widget.body.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                widget.body,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.caption.copyWith(color: p.mut),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
