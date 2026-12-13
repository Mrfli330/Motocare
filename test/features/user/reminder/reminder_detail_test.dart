import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motocare/data/models/reminder_model.dart';
import 'package:motocare/data/models/user_model.dart';
import 'package:motocare/features/user/reminder/reminder_detail_screen.dart';

UserModel _user() => UserModel(
  id: 1,
  fullName: 'Budi',
  email: 'budi@example.com',
  passwordHash: 'x',
  roles: ['user'],
  createdAt: DateTime.now().toIso8601String(),
);

ReminderModel _reminder({
  String status = 'Akan Datang',
  String? targetDate,
  int? targetOdometer,
  String? description = 'Ganti oli mesin',
}) {
  final now = DateTime.now();
  return ReminderModel(
    id: 1,
    userId: 1,
    title: 'Servis Oli Honda Beat',
    description: description,
    targetDate: targetDate,
    targetOdometer: targetOdometer,
    status: status,
    createdAt: now.toIso8601String(),
  );
}

Widget _wrap(Widget child) => MaterialApp(home: child);

void main() {
  group('ReminderDetailScreen', () {
    testWidgets('menampilkan nama servis, tanggal, status, dan catatan', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          ReminderDetailScreen(
            user: _user(),
            reminder: _reminder(
              targetDate: DateTime.now()
                  .add(const Duration(days: 3))
                  .toIso8601String()
                  .split('T')[0],
            ),
          ),
        ),
      );

      expect(find.text('Servis Oli Honda Beat'), findsOneWidget);
      expect(find.text('Ganti oli mesin'), findsOneWidget);
      expect(find.text('Akan Datang'), findsOneWidget);
      expect(find.text('Catatan / Deskripsi'), findsOneWidget);
      expect(find.text('Tandai Selesai'), findsOneWidget);
      expect(find.text('Edit Pengingat'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'menampilkan target odometer bila pengingat berbasis odometer',
      (tester) async {
        await tester.pumpWidget(
          _wrap(
            ReminderDetailScreen(
              user: _user(),
              reminder: _reminder(targetOdometer: 15000),
            ),
          ),
        );

        expect(find.textContaining('15.000'), findsOneWidget);
      },
    );

    testWidgets('tidak menampilkan tombol Tandai Selesai bila sudah Selesai', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          ReminderDetailScreen(
            user: _user(),
            reminder: _reminder(status: 'Selesai', targetOdometer: 100),
          ),
        ),
      );

      expect(find.text('Tandai Selesai'), findsNothing);
      expect(find.text('Selesai'), findsWidgets);
    });

    testWidgets('tombol Hapus meminta konfirmasi', (tester) async {
      await tester.pumpWidget(
        _wrap(
          ReminderDetailScreen(
            user: _user(),
            reminder: _reminder(targetOdometer: 100),
          ),
        ),
      );

      await tester.tap(find.byIcon(Icons.delete).first);
      await tester.pumpAndSettle();

      expect(find.text('Hapus Pengingat'), findsOneWidget);
      expect(find.text('Batal'), findsOneWidget);
      // Batal: dialog ditutup, layar detail tetap terbuka.
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(find.text('Hapus Pengingat'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('status dihitung ulang: tanggal lampau => Terlewat', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          ReminderDetailScreen(
            user: _user(),
            reminder: _reminder(
              status: 'Akan Datang',
              targetDate: DateTime.now()
                  .subtract(const Duration(days: 5))
                  .toIso8601String()
                  .split('T')[0],
            ),
          ),
        ),
      );

      expect(find.text('Terlewat'), findsOneWidget);
    });
  });
}
