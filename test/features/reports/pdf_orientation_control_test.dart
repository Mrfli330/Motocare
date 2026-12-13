import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motocare/features/reports/pdf_service.dart' show PdfOrientation;
import 'package:motocare/features/reports/widgets/pdf_orientation_control.dart';

/// Harness minimal: satu state orientasi, dipakai bersama oleh pemilih di
/// atas preview dan ikon toolbar bawah (meniru kedua layar PDF).
class _SyncHarness extends StatefulWidget {
  const _SyncHarness();

  @override
  State<_SyncHarness> createState() => _SyncHarnessState();
}

class _SyncHarnessState extends State<_SyncHarness> {
  PdfOrientation _orientation = PdfOrientation.portrait;
  int changes = 0;

  PdfOrientation get orientation => _orientation;

  void _set(PdfOrientation o) {
    if (_orientation == o) return;
    setState(() {
      _orientation = o;
      changes++;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        body: Column(
          children: [
            PdfOrientationSelector(value: _orientation, onChanged: _set),
            PdfOrientationToolbarButton(
              value: _orientation,
              onToggle: () => _set(
                _orientation == PdfOrientation.portrait
                    ? PdfOrientation.landscape
                    : PdfOrientation.portrait,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

bool _isSelected(WidgetTester tester, Key key) {
  final chip = tester.widget<PdfOrientationChip>(find.byKey(key));
  return chip.selected;
}

void main() {
  test('pdfPageFormatFor / pdfOrientationOf konsisten untuk A4', () {
    expect(
      pdfOrientationOf(pdfPageFormatFor(PdfOrientation.portrait)),
      PdfOrientation.portrait,
    );
    expect(
      pdfOrientationOf(pdfPageFormatFor(PdfOrientation.landscape)),
      PdfOrientation.landscape,
    );
    final portrait = pdfPageFormatFor(PdfOrientation.portrait);
    final landscape = pdfPageFormatFor(PdfOrientation.landscape);
    expect(portrait.height, greaterThan(portrait.width));
    expect(landscape.width, greaterThan(landscape.height));
  });

  testWidgets('default portrait: chip Portrait aktif, toolbar ikon portrait', (
    tester,
  ) async {
    await tester.pumpWidget(_SyncHarness());

    expect(_isSelected(tester, PdfOrientationSelector.portraitKey), isTrue);
    expect(_isSelected(tester, PdfOrientationSelector.landscapeKey), isFalse);
    expect(
      tester
          .widget<Icon>(
            find.descendant(
              of: find.byKey(PdfOrientationToolbarButton.toolbarKey),
              matching: find.byType(Icon),
            ),
          )
          .icon,
      Icons.screen_rotation_alt,
    );
  });

  testWidgets('satu ketukan chip Landscape langsung sync ke toolbar', (
    tester,
  ) async {
    await tester.pumpWidget(_SyncHarness());

    await tester.tap(find.byKey(PdfOrientationSelector.landscapeKey));
    await tester.pumpAndSettle();

    expect(_isSelected(tester, PdfOrientationSelector.landscapeKey), isTrue);
    expect(_isSelected(tester, PdfOrientationSelector.portraitKey), isFalse);
    expect(
      tester
          .widget<Icon>(
            find.descendant(
              of: find.byKey(PdfOrientationToolbarButton.toolbarKey),
              matching: find.byType(Icon),
            ),
          )
          .icon,
      Icons.screen_rotation,
    );
    expect(
      tester.state<_SyncHarnessState>(find.byType(_SyncHarness)).changes,
      1,
    );
  });

  testWidgets('satu ketukan toolbar langsung sync ke chip', (tester) async {
    await tester.pumpWidget(_SyncHarness());

    await tester.tap(find.byKey(PdfOrientationToolbarButton.toolbarKey));
    await tester.pumpAndSettle();

    expect(_isSelected(tester, PdfOrientationSelector.landscapeKey), isTrue);
    expect(
      tester
          .widget<Icon>(
            find.descendant(
              of: find.byKey(PdfOrientationToolbarButton.toolbarKey),
              matching: find.byType(Icon),
            ),
          )
          .icon,
      Icons.screen_rotation,
    );

    await tester.tap(find.byKey(PdfOrientationSelector.portraitKey));
    await tester.pumpAndSettle();

    expect(_isSelected(tester, PdfOrientationSelector.portraitKey), isTrue);
    expect(
      tester
          .widget<Icon>(
            find.descendant(
              of: find.byKey(PdfOrientationToolbarButton.toolbarKey),
              matching: find.byType(Icon),
            ),
          )
          .icon,
      Icons.screen_rotation_alt,
    );
  });

  testWidgets('klik dua arah berulang: chip <-> toolbar tetap konsisten', (
    tester,
  ) async {
    await tester.pumpWidget(_SyncHarness());
    final state = tester.state<_SyncHarnessState>(find.byType(_SyncHarness));

    // Portrait -> Landscape via toolbar
    await tester.tap(find.byKey(PdfOrientationToolbarButton.toolbarKey));
    await tester.pumpAndSettle();
    expect(state.orientation, PdfOrientation.landscape);
    expect(_isSelected(tester, PdfOrientationSelector.landscapeKey), isTrue);

    // Landscape -> Portrait via chip
    await tester.tap(find.byKey(PdfOrientationSelector.portraitKey));
    await tester.pumpAndSettle();
    expect(state.orientation, PdfOrientation.portrait);
    expect(_isSelected(tester, PdfOrientationSelector.portraitKey), isTrue);

    // Portrait -> Landscape via chip
    await tester.tap(find.byKey(PdfOrientationSelector.landscapeKey));
    await tester.pumpAndSettle();
    expect(state.orientation, PdfOrientation.landscape);

    // Landscape -> Portrait via toolbar
    await tester.tap(find.byKey(PdfOrientationToolbarButton.toolbarKey));
    await tester.pumpAndSettle();
    expect(state.orientation, PdfOrientation.portrait);
    expect(state.changes, 4);

    // Ikon toolbar selalu mengikuti state tunggal
    expect(
      tester
          .widget<Icon>(
            find.descendant(
              of: find.byKey(PdfOrientationToolbarButton.toolbarKey),
              matching: find.byType(Icon),
            ),
          )
          .icon,
      Icons.screen_rotation_alt,
    );
  });

  testWidgets('area sentuh chip >= 48x48 dan ikon toolbar >= 48x48', (
    tester,
  ) async {
    await tester.pumpWidget(_SyncHarness());

    for (final key in [
      PdfOrientationSelector.portraitKey,
      PdfOrientationSelector.landscapeKey,
      PdfOrientationToolbarButton.toolbarKey,
    ]) {
      final size = tester.getSize(find.byKey(key));
      expect(size.width, greaterThanOrEqualTo(48), reason: '$key lebar');
      expect(size.height, greaterThanOrEqualTo(48), reason: '$key tinggi');
    }
  });

  testWidgets('tap chip yang sudah aktif tidak mengubah state', (tester) async {
    await tester.pumpWidget(_SyncHarness());

    await tester.tap(find.byKey(PdfOrientationSelector.portraitKey));
    await tester.pumpAndSettle();

    expect(
      tester.state<_SyncHarnessState>(find.byType(_SyncHarness)).changes,
      0,
    );
  });

  testWidgets('enabled=false mematikan kedua chip', (tester) async {
    int calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PdfOrientationSelector(
            value: PdfOrientation.portrait,
            enabled: false,
            onChanged: (_) => calls++,
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(PdfOrientationSelector.landscapeKey));
    await tester.pumpAndSettle();

    expect(calls, 0);
  });
}
