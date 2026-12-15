import 'package:flutter_test/flutter_test.dart';
import 'package:motocare/utils/formatters.dart';

void main() {
  group('Formatters local timezone', () {
    test('formatDate keeps pure YYYY-MM-DD date unchanged', () {
      expect(Formatters.formatDate('2026-12-14'), '14 Desember 2026');
    });

    test('formatDate converts full UTC ISO timestamp to local date', () {
      const utcIso = '2026-12-14T22:30:00Z';
      final expectedLocal = DateTime.parse(utcIso).toLocal();
      final formatted = Formatters.formatDate(utcIso);
      expect(formatted, contains('${expectedLocal.year}'));
      expect(formatted, startsWith('${expectedLocal.day} '));
    });

    test('formatTime and formatDateTime convert DateTime to local time', () {
      final utcDt = DateTime.utc(2026, 12, 14, 14, 15);
      final localDt = utcDt.toLocal();
      final hh = localDt.hour.toString().padLeft(2, '0');
      final mm = localDt.minute.toString().padLeft(2, '0');

      expect(Formatters.formatTime(utcDt), '$hh:$mm');
      expect(Formatters.formatDateTime(utcDt), endsWith('($hh:$mm)'));
      expect(Formatters.formatTime(null), '');
      expect(Formatters.formatDateTime(null), '-');
    });
  });
}
