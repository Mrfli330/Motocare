import 'package:flutter_test/flutter_test.dart';
import 'package:motocare/services/damage_report_storage_service.dart';

void main() {
  group('DamageReportStorageService path konvensi', () {
    test('path damage report memakai userId sebagai segmen pertama', () {
      expect(
        DamageReportStorageService.serviceRequestPath(
          'user-1',
          'req-42',
          'foto.jpg',
        ),
        'user-1/req-42/foto.jpg',
      );
    });

    test('isOwnedByUser true bila path dimulai dengan userId', () {
      expect(
        DamageReportStorageService.isOwnedByUser(
          'user-1/req-42/foto.jpg',
          'user-1',
        ),
        isTrue,
      );
    });

    test('isOwnedByUser false bila userId lain', () {
      expect(
        DamageReportStorageService.isOwnedByUser(
          'user-1/req-42/foto.jpg',
          'user-2',
        ),
        isFalse,
      );
    });

    test('isOnline false saat Supabase tidak terkonfigurasi', () {
      expect(DamageReportStorageService().isOnline, isFalse);
    });

    test('upload melempar exception saat offline', () async {
      expect(
        () => DamageReportStorageService().upload(
          userId: 'user-1',
          serviceRequestId: 'req-1',
          fileName: 'foto.jpg',
          fileBytes: [1, 2, 3],
        ),
        throwsA(isA<Exception>()),
      );
    });
  });
}
