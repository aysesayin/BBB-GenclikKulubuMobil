import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/app_text_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// WCAG 1.3.1 / 4.1.2 / 2.5.3: alanın üstündeki görünen etiket, alanın erişilebilir adıdır ve iki kez okunmaz.
void main() {
  testWidgets('görünen etiket metin alanının adı olur', (t) async {
    final handle = t.ensureSemantics();
    await t.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: const Scaffold(body: AppTextField(label: 'E-posta', hint: 'ornek@posta.com')),
    ));

    final field = t.getSemantics(find.byType(EditableText)).getSemanticsData();
    expect(field.flagsCollection.isTextField, isTrue);
    expect(field.label, startsWith('E-posta'));
    // Etiket ayrı bir düğüm olarak okunmaz.
    expect(find.bySemanticsLabel('E-posta'), findsNothing);
    handle.dispose();
  });
}
