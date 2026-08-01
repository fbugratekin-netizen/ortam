import 'package:flutter_test/flutter_test.dart';
import 'package:ortam_app/app/ortam_app.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('authenticated user reaches home shell', (tester) async {
    SharedPreferences.setMockInitialValues({
      'demo_authenticated': true,
      'onboarding_completed': true,
    });

    await tester.pumpWidget(const OrtamApp());
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pumpAndSettle();

    expect(find.text('Bugün nasıl\ntanışmak istersin?'), findsOneWidget);
    expect(find.text('Ana Sayfa'), findsOneWidget);
    expect(find.text('Semt'), findsWidgets);
    expect(find.text('Sohbet'), findsWidgets);
    expect(find.text('Profil'), findsWidgets);
  });

  testWidgets('guest sees welcome screen', (tester) async {
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(const OrtamApp());
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pumpAndSettle();

    expect(find.text('Şehrin sosyal\nortamına katıl.'), findsOneWidget);
    expect(find.text('Giriş yap'), findsOneWidget);
    expect(find.text('Demo akışını dene'), findsOneWidget);
  });
}
