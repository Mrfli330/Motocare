import 'package:flutter_test/flutter_test.dart';
import 'package:motocare/data/models/conversation_model.dart';

void main() {
  group('ConversationModel.fromJson', () {
    test('parse baris Supabase conversations', () {
      final c = ConversationModel.fromJson(const {
        'id': 'conv-1',
        'user_id': 'user-1',
        'workshop_id': 'workshop-1',
        'created_at': '2026-12-08T10:00:00Z',
        'updated_at': '2026-12-08T11:00:00Z',
      });

      expect(c.id, 'conv-1');
      expect(c.userId, 'user-1');
      expect(c.workshopId, 'workshop-1');
      expect(c.createdAt, isNotNull);
      expect(c.updatedAt, isNotNull);
    });

    test('updated_at null tetap ter-parse', () {
      final c = ConversationModel.fromJson(const {
        'id': 'conv-2',
        'user_id': 'user-1',
        'workshop_id': 'workshop-1',
        'created_at': '2026-12-08T10:00:00Z',
        'updated_at': null,
      });

      expect(c.id, 'conv-2');
      expect(c.updatedAt, isNull);
    });

    test('parse profile email dan lastMessage dari nested messages', () {
      final c = ConversationModel.fromJson(const {
        'id': 'conv-3',
        'user_id': 'user-1',
        'workshop_id': 'workshop-1',
        'created_at': '2026-12-08T10:00:00Z',
        'profiles': {
          'full_name': 'Budi',
          'email': 'budi@test.com',
        },
        'workshops': {'name': 'Bengkel Maju'},
        'messages': [
          {
            'id': 'm1',
            'sender_id': 'user-1',
            'message': 'Pesan lama',
            'is_read': true,
            'created_at': '2026-12-08T10:01:00Z',
          },
          {
            'id': 'm2',
            'sender_id': 'owner-1',
            'message': 'Balasan terbaru',
            'is_read': false,
            'created_at': '2026-12-08T10:05:00Z',
          },
        ],
      });

      expect(c.userName, 'Budi');
      expect(c.userEmail, 'budi@test.com');
      expect(c.workshopName, 'Bengkel Maju');
      expect(c.messageCount, 2);
      expect(c.lastMessage, 'Balasan terbaru');
      expect(c.lastMessageSenderId, 'owner-1');
    });
  });

  group('ConversationModel.toInsertMap', () {
    test('hanya user_id + workshop_id (id/created_at server)', () {
      const c = ConversationModel(
        id: '',
        userId: 'user-1',
        workshopId: 'workshop-1',
      );

      expect(c.toInsertMap(), {
        'user_id': 'user-1',
        'workshop_id': 'workshop-1',
      });
    });
  });

  group('ConversationModel.isParticipant', () {
    const c = ConversationModel(
      id: 'conv-1',
      userId: 'user-1',
      workshopId: 'workshop-1',
    );

    test('user pemilik adalah peserta', () {
      expect(c.isParticipant('user-1', ownerId: 'owner-9'), isTrue);
    });

    test('owner bengkel adalah peserta', () {
      expect(c.isParticipant('owner-9', ownerId: 'owner-9'), isTrue);
    });

    test('pihak ketiga bukan peserta', () {
      expect(c.isParticipant('orang-asing', ownerId: 'owner-9'), isFalse);
    });
  });
}
