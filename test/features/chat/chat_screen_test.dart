import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motocare/features/chat/chat_screen.dart';

void main() {
  testWidgets('ChatScreen menampilkan input dan tombol kirim (offline)',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: ChatScreen(
          conversationId: 'conv-1',
          currentUserId: 'user-1',
          title: 'Chat Bengkel',
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Chat Bengkel'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    expect(find.byIcon(Icons.send), findsOneWidget);
    expect(find.byIcon(Icons.attach_file), findsOneWidget);
    expect(find.text('Belum ada pesan'), findsOneWidget);
  });

  testWidgets('kirim pesan offline menampilkan error', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: ChatScreen(
          conversationId: 'conv-1',
          currentUserId: 'user-1',
          title: 'Chat Bengkel',
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    await tester.enterText(find.byType(TextField), 'Halo bengkel');
    await tester.tap(find.byIcon(Icons.send));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.textContaining('Gagal mengirim'), findsOneWidget);
  });
}
