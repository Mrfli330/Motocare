import 'package:flutter_test/flutter_test.dart';
import 'package:motocare/data/repositories/conversation_repository.dart';

void main() {
  group('ConversationRepository (offline, client=null)', () {
    final repo = ConversationRepository();

    test('isOnline false', () {
      expect(repo.isOnline, isFalse);
    });

    test('listMine mengembalikan list kosong', () async {
      expect(await repo.listMine(), isEmpty);
    });

    test('listForWorkshop mengembalikan list kosong', () async {
      expect(await repo.listForWorkshop('workshop-1'), isEmpty);
    });

    test('findByUserAndWorkshop mengembalikan null', () async {
      expect(
        await repo.findByUserAndWorkshop('user-1', 'workshop-1'),
        isNull,
      );
    });

    test('getOrCreate melempar exception saat offline', () async {
      expect(
        () => repo.getOrCreate(userId: 'user-1', workshopId: 'workshop-1'),
        throwsA(isA<Exception>()),
      );
    });
  });
}
