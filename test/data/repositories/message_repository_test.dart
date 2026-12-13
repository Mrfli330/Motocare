import 'package:flutter_test/flutter_test.dart';
import 'package:motocare/data/repositories/message_repository.dart';

void main() {
  group('MessageRepository (offline, client=null)', () {
    final repo = MessageRepository();

    test('isOnline false', () {
      expect(repo.isOnline, isFalse);
    });

    test('listForConversation mengembalikan list kosong', () async {
      expect(await repo.listForConversation('conv-1'), isEmpty);
    });

    test('send melempar exception saat offline', () async {
      expect(
        () => repo.send(
          conversationId: 'conv-1',
          senderId: 'user-1',
          message: 'Halo',
        ),
        throwsA(isA<Exception>()),
      );
    });

    test('markRead melempar exception saat offline', () async {
      expect(
        () => repo.markRead('msg-1'),
        throwsA(isA<Exception>()),
      );
    });

    test('streamForConversation mengembalikan null saat offline', () {
      expect(repo.streamForConversation('conv-1'), isNull);
    });
  });
}
