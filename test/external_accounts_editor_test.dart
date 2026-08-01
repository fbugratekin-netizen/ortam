import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ortam_app/features/taste/presentation/external_accounts_editor.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('service cards replace manual taste as the primary experience', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ExternalAccountsEditor(enabled: true),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Bağlantılarım ve zevk servisleri'), findsOneWidget);
    expect(find.text('Spotify’ı bağla'), findsOneWidget);
    expect(find.text('Profil bağlantısı ekle'), findsOneWidget);
    expect(find.text('Steam’i bağla'), findsOneWidget);
    expect(find.text('Profil ön izlemesi'), findsOneWidget);
    expect(
      find.text('Profilinde gösterilecek bağlı servis yok.'),
      findsOneWidget,
    );
    expect(find.text('Yedek manuel zevk seçimi'), findsOneWidget);
    expect(find.text('Zevk profilin'), findsNothing);

    await tester.ensureVisible(find.text('Yedek manuel zevk seçimi'));
    await tester.tap(find.text('Yedek manuel zevk seçimi'));
    await tester.pumpAndSettle();
    expect(find.text('Zevk profilin'), findsOneWidget);
  });
}
