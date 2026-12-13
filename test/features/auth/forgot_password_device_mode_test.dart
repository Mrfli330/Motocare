import "package:flutter/material.dart";
import "package:flutter_test/flutter_test.dart";
import "package:motocare/features/auth/screens/forgot_password_screen.dart";

void main() {
  testWidgets("toggle mode menampilkan label Recovery Code Perangkat", (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: ForgotPasswordScreen()));
    expect(find.text("Recovery Akun"), findsOneWidget);
    expect(find.text("Recovery Perangkat"), findsOneWidget);

    await tester.tap(find.text("Recovery Perangkat"));
    await tester.pumpAndSettle();
    expect(find.text("Recovery Code Perangkat"), findsOneWidget);
    expect(find.text("Kode Pemulihan (Recovery Code)"), findsNothing);
  });
}
