import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan_tasks/daily_spin.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/tasks/spin/widgets/spin_wheel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _slices = [
  SpinSlice(id: 's1', amount: 10),
  SpinSlice(id: 's2', amount: 20),
  SpinSlice(id: 's3', amount: 50),
  SpinSlice(id: 's4', amount: 100),
];

Widget _app(Widget child, {bool reduceMotion = false}) => MaterialApp(
  theme: AppTheme.light,
  builder: (context, c) => MediaQuery(
    data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
    child: c!,
  ),
  home: Scaffold(body: child),
);

/// Sallama modunda çark sonuçla birlikte yeni kurulur: hedef baştan doluyken de dönüp [onEnd] çağrılmalı.
void main() {
  testWidgets('hedef baştan doluysa çark döner ve onEnd çağrılır', (tester) async {
    var ended = 0;
    await tester.pumpWidget(
      _app(SpinWheel(slices: _slices, targetIndex: 2, onEnd: () => ended++, semanticLabel: 'Çark')),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(ended, 1);
  });

  testWidgets('hareketi azalt açıkken hedef baştan doluysa onEnd yine çağrılır', (tester) async {
    var ended = 0;
    await tester.pumpWidget(
      _app(
        SpinWheel(slices: _slices, targetIndex: 1, onEnd: () => ended++, semanticLabel: 'Çark'),
        reduceMotion: true,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(ended, 1);
  });

  testWidgets('hedef null iken onEnd çağrılmaz', (tester) async {
    var ended = 0;
    await tester.pumpWidget(
      _app(SpinWheel(slices: _slices, targetIndex: null, onEnd: () => ended++, semanticLabel: 'Çark')),
    );
    await tester.pump(const Duration(seconds: 5));
    expect(ended, 0);
  });
}
