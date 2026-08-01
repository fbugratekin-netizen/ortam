import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ortam_app/core/theme/ortam_theme.dart';
import 'package:ortam_app/core/widgets/ortam_segmented_tabs.dart';
import 'package:ortam_app/features/chat/presentation/chat_screen.dart';
import 'package:ortam_app/features/neighborhood/presentation/neighborhood_screen.dart';
import 'package:ortam_app/features/profile/presentation/profile_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('premium segmented tabs change selection', (tester) async {
    var selected = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: OrtamTheme.dark,
        home: StatefulBuilder(
          builder: (context, setState) => Scaffold(
            body: OrtamSegmentedTabs(
              items: const [
                OrtamTabItem(label: 'Akış', icon: Icons.dynamic_feed_rounded),
                OrtamTabItem(label: 'Fakülteler'),
              ],
              selectedIndex: selected,
              onChanged: (index) => setState(() => selected = index),
              accentColor: Colors.purple,
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Fakülteler'));
    await tester.pumpAndSettle();
    expect(selected, 1);
  });

  testWidgets('Semt uses Open Community and All Plans instead of time tabs',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(theme: OrtamTheme.dark, home: const NeighborhoodScreen()),
    );
    await tester.pumpAndSettle();

    expect(find.text('Açık Topluluk'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Tüm Planlar'),
      220,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Tüm Planlar'), findsOneWidget);
    expect(find.text('23:00 sonrası'), findsNothing);
  });

  testWidgets('archive button toggles back to messages', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: OrtamTheme.dark,
        home: const Scaffold(body: ChatScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.archive_outlined));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.chat_bubble_outline_rounded), findsOneWidget);

    await tester.tap(find.byIcon(Icons.chat_bubble_outline_rounded));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.archive_outlined), findsOneWidget);
  });

  testWidgets('profile edit action is a menu card, not a top bar pencil',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: OrtamTheme.dark,
        home: const Scaffold(body: ProfileScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Profilini düzenle'), findsOneWidget);
    expect(find.byTooltip('Profili düzenle'), findsNothing);
  });
}
