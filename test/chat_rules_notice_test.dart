import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ortam_app/features/chat/data/local_chat_store.dart';
import 'package:ortam_app/features/chat/presentation/chat_room_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('user chat shows the translucent general rules notice',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final room = await LocalChatStore.ensureSingleRoom();

    await tester.pumpWidget(
      MaterialApp(
        home: ChatRoomScreen(roomId: room.id),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Genel sohbet kuralları'), findsOneWidget);
    expect(
      find.textContaining('Taciz, tehdit, spam ve para isteme yasaktır.'),
      findsOneWidget,
    );
  });
}
