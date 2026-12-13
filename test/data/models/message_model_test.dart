import 'package:flutter_test/flutter_test.dart';
import 'package:motocare/data/models/message_model.dart';

void main() {
  group('MessageModel.fromJson', () {
    test('parse baris Supabase messages', () {
      final m = MessageModel.fromJson(const {
        'id': 'msg-1',
        'conversation_id': 'conv-1',
        'sender_id': 'user-1',
        'message': 'Halo, motor saya rusak',
        'attachment_url': null,
        'is_read': false,
        'created_at': '2026-12-08T10:00:00Z',
      });

      expect(m.id, 'msg-1');
      expect(m.conversationId, 'conv-1');
      expect(m.senderId, 'user-1');
      expect(m.message, 'Halo, motor saya rusak');
      expect(m.attachmentUrl, isNull);
      expect(m.isRead, isFalse);
      expect(m.createdAt, isNotNull);
    });

    test('attachment_url terisi di-parse', () {
      final m = MessageModel.fromJson(const {
        'id': 'msg-2',
        'conversation_id': 'conv-1',
        'sender_id': 'owner-1',
        'message': 'Oke, ditunggu',
        'attachment_url': 'owner-1/conv-1/foto.jpg',
        'is_read': true,
        'created_at': '2026-12-08T10:05:00Z',
      });

      expect(m.attachmentUrl, 'owner-1/conv-1/foto.jpg');
      expect(m.isRead, isTrue);
    });
  });

  group('MessageModel.isOwnMessage', () {
    const m = MessageModel(
      id: 'msg-1',
      conversationId: 'conv-1',
      senderId: 'user-1',
      message: 'hai',
    );

    test('true bila pengirim sama dengan user id', () {
      expect(m.isOwnMessage('user-1'), isTrue);
    });

    test('false bila pengirim berbeda', () {
      expect(m.isOwnMessage('owner-1'), isFalse);
    });
  });

  group('MessageModel.toInsertMap', () {
    test('hanya conversation_id, sender_id, message', () {
      const m = MessageModel(
        id: '',
        conversationId: 'conv-1',
        senderId: 'user-1',
        message: 'Halo',
      );

      expect(m.toInsertMap(), {
        'conversation_id': 'conv-1',
        'sender_id': 'user-1',
        'message': 'Halo',
      });
    });

    test('menyertakan attachment_url bila ada', () {
      const m = MessageModel(
        id: '',
        conversationId: 'conv-1',
        senderId: 'user-1',
        message: 'Lihat foto',
        attachmentUrl: 'user-1/conv-1/foto.jpg',
      );

      expect(m.toInsertMap(), {
        'conversation_id': 'conv-1',
        'sender_id': 'user-1',
        'message': 'Lihat foto',
        'attachment_url': 'user-1/conv-1/foto.jpg',
      });
    });
  });

  group('MessageModel.mergeRealtimeRows', () {
    test('dedup id dan urutkan createdAt menaik', () {
      final merged = MessageModel.mergeRealtimeRows(
        existing: [
          MessageModel(
            id: 'msg-1',
            conversationId: 'conv-1',
            senderId: 'user-1',
            message: 'lama',
            createdAt: DateTime.utc(2026, 12, 8, 10, 0),
          ),
        ],
        incomingRows: const [
          {
            'id': 'msg-2',
            'conversation_id': 'conv-1',
            'sender_id': 'owner-1',
            'message': 'baru',
            'is_read': false,
            'created_at': '2026-12-08T10:05:00Z',
          },
          {
            'id': 'msg-1',
            'conversation_id': 'conv-1',
            'sender_id': 'user-1',
            'message': 'lama',
            'is_read': true,
            'created_at': '2026-12-08T10:00:00Z',
          },
        ],
      );

      expect(merged.map((m) => m.id).toList(), ['msg-1', 'msg-2']);
      expect(merged.first.isRead, isTrue);
    });
  });
}
