import 'package:flutter_test/flutter_test.dart';
import 'package:motocare/services/storage_path_helper.dart';

void main() {
  group('StoragePathHelper signed URL guard', () {
    test('canCreateSignedUrl true bila relasi transaction terbukti', () {
      expect(
        StoragePathHelper.canCreateSignedUrl(
          path: 'user-1/req-42/foto.jpg',
          requesterId: 'owner-1',
          relationVerified: true,
        ),
        isTrue,
      );
    });

    test('canCreateSignedUrl false bila relasi TIDAK terbukti', () {
      expect(
        StoragePathHelper.canCreateSignedUrl(
          path: 'user-1/req-42/foto.jpg',
          requesterId: 'owner-1',
          relationVerified: false,
        ),
        isFalse,
      );
    });

    test('canCreateSignedUrl false bila path kosong', () {
      expect(
        StoragePathHelper.canCreateSignedUrl(
          path: '',
          requesterId: 'owner-1',
          relationVerified: true,
        ),
        isFalse,
      );
    });

    test('canCreateSignedUrl false bila requester kosong', () {
      expect(
        StoragePathHelper.canCreateSignedUrl(
          path: 'user-1/req-42/foto.jpg',
          requesterId: '',
          relationVerified: true,
        ),
        isFalse,
      );
    });

    test('signedUrl expiry default 300 detik (5 menit)', () {
      expect(StoragePathHelper.defaultSignedUrlExpirySeconds, 300);
    });
  });
}
