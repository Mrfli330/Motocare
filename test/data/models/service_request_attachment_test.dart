import 'package:flutter_test/flutter_test.dart';
import 'package:motocare/data/repositories/service_request_repository.dart';

void main() {
  group('ServiceRequestRepository.addAttachment (offline, client=null)', () {
    final repo = ServiceRequestRepository();

    test('addAttachment melempar exception saat offline', () async {
      expect(
        () => repo.addAttachment(
          'req-1',
          'user-1/req-1/foto.jpg',
          fileType: 'image',
        ),
        throwsA(isA<Exception>()),
      );
    });
  });
}
