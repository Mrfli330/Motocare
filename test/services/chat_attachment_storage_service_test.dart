import 'package:flutter_test/flutter_test.dart';
import 'package:motocare/services/chat_attachment_storage_service.dart';

void main() {
  group('ChatAttachmentStorageService.chatAttachmentPath', () {
    test('format {senderId}/{conversationId}/{fileName}', () {
      expect(
        ChatAttachmentStorageService.chatAttachmentPath(
          'user-1',
          'conv-1',
          'foto.jpg',
        ),
        'user-1/conv-1/foto.jpg',
      );
    });
  });

  group('ChatAttachmentStorageService.canCreateSignedUrl', () {
    test('relationVerified=true + path/requester tidak kosong -> true', () {
      expect(
        ChatAttachmentStorageService.canCreateSignedUrl(
          path: 'user-1/conv-1/foto.jpg',
          requesterId: 'owner-1',
          relationVerified: true,
        ),
        isTrue,
      );
    });

    test('relationVerified=false -> false (diblokir)', () {
      expect(
        ChatAttachmentStorageService.canCreateSignedUrl(
          path: 'user-1/conv-1/foto.jpg',
          requesterId: 'orang-asing',
          relationVerified: false,
        ),
        isFalse,
      );
    });

    test('path kosong -> false', () {
      expect(
        ChatAttachmentStorageService.canCreateSignedUrl(
          path: '',
          requesterId: 'owner-1',
          relationVerified: true,
        ),
        isFalse,
      );
    });
  });

  group('ChatAttachmentStorageService (offline, client=null)', () {
    final service = ChatAttachmentStorageService();

    test('isOnline false', () {
      expect(service.isOnline, isFalse);
    });

    test('upload melempar exception saat offline', () async {
      expect(
        () => service.upload(
          senderId: 'user-1',
          conversationId: 'conv-1',
          fileName: 'foto.jpg',
          fileBytes: [1, 2, 3],
        ),
        throwsA(isA<Exception>()),
      );
    });
  });
}
