import 'package:flutter_test/flutter_test.dart';
import 'package:motocare/services/storage_path_helper.dart';

void main() {
  group('StoragePathHelper.build', () {
    test('avatar selalu di bawah userId', () {
      expect(
        StoragePathHelper.avatarPath('user-1', 'me.jpg'),
        'user-1/me.jpg',
      );
    });

    test('workshop image memakai ownerId sebagai segmen pertama', () {
      expect(
        StoragePathHelper.workshopImagePath('owner-9', 'photo.jpg'),
        'owner-9/photo.jpg',
      );
    });

    test('damage report memakai userId + serviceRequestId', () {
      expect(
        StoragePathHelper.damageReportPath('user-1', 'req-42', 'foto.jpg'),
        'user-1/req-42/foto.jpg',
      );
    });

    test('repair evidence memakai ownerId + serviceRequestId', () {
      expect(
        StoragePathHelper.repairEvidencePath('owner-1', 'req-42', 'bukti.jpg'),
        'owner-1/req-42/bukti.jpg',
      );
    });

    test('chat attachment memakai senderId + conversationId', () {
      expect(
        StoragePathHelper.chatAttachmentPath('user-1', 'conv-7', 'file.png'),
        'user-1/conv-7/file.png',
      );
    });
  });

  group('StoragePathHelper.isFirstSegmentOwnedBy', () {
    test('true bila segmen pertama == userId pemanggil', () {
      expect(
        StoragePathHelper.isFirstSegmentOwnedBy(
          'user-1/req-42/foto.jpg',
          'user-1',
        ),
        isTrue,
      );
    });

    test('false bila segmen pertama milik orang lain', () {
      expect(
        StoragePathHelper.isFirstSegmentOwnedBy(
          'user-2/req-42/foto.jpg',
          'user-1',
        ),
        isFalse,
      );
    });

    test('false untuk path kosong atau tanpa segmen', () {
      expect(StoragePathHelper.isFirstSegmentOwnedBy('', 'user-1'), isFalse);
      expect(
        StoragePathHelper.isFirstSegmentOwnedBy('solo.jpg', 'user-1'),
        isFalse,
      );
    });
  });
}
