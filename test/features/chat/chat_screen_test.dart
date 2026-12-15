import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motocare/data/models/message_model.dart';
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

  testWidgets('pesan sendiri rata kanan dan pesan lawan rata kiri',
      (tester) async {
    final messages = [
      MessageModel(
        id: 'm1',
        conversationId: 'conv-1',
        senderId: 'user-1',
        message: 'Halo, bengkel buka?',
        createdAt: DateTime(2026, 12, 14, 9, 0),
      ),
      MessageModel(
        id: 'm2',
        conversationId: 'conv-1',
        senderId: 'owner-1',
        message: 'Buka kak, silakan datang.',
        createdAt: DateTime(2026, 12, 14, 9, 1),
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: ChatScreen(
          conversationId: 'conv-1',
          currentUserId: 'user-1',
          title: 'Chat Bengkel',
          peerName: 'Bengkel Maju',
          peerSubtitle: 'Bengkel',
          initialMessagesForTest: messages,
          skipInitialFetch: true,
        ),
      ),
    );
    await tester.pump();

    final ownAlign = tester.widget<Align>(
      find
          .ancestor(
            of: find.text('Halo, bengkel buka?'),
            matching: find.byType(Align),
          )
          .first,
    );
    expect(ownAlign.alignment, Alignment.centerRight);

    final peerAlign = tester.widget<Align>(
      find
          .ancestor(
            of: find.text('Buka kak, silakan datang.'),
            matching: find.byType(Align),
          )
          .first,
    );
    expect(peerAlign.alignment, Alignment.centerLeft);
    expect(find.text('Bengkel Maju'), findsWidgets);
  });

  testWidgets('lampiran gambar HTTP merender Image widget', (tester) async {
    final messages = [
      MessageModel(
        id: 'm-img',
        conversationId: 'conv-1',
        senderId: 'user-1',
        message: 'Lampiran foto',
        attachmentUrl: 'https://example.com/foto-rusak.jpg',
        createdAt: DateTime(2026, 12, 14, 9, 5),
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: ChatScreen(
          conversationId: 'conv-1',
          currentUserId: 'user-1',
          title: 'Chat Bengkel',
          initialMessagesForTest: messages,
          skipInitialFetch: true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(Image), findsOneWidget);
  });
}
