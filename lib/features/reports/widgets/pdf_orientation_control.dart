import 'package:flutter/material.dart';
import 'package:motocare/features/reports/pdf_service.dart' show PdfOrientation;
import 'package:pdf/pdf.dart';

/// Konversi satu arah orientasi -> format halaman PDF (A4).
PdfPageFormat pdfPageFormatFor(PdfOrientation orientation) =>
    orientation == PdfOrientation.landscape
    ? PdfPageFormat.a4.landscape
    : PdfPageFormat.a4;

/// Konversi format halaman PDF -> orientasi.
PdfOrientation pdfOrientationOf(PdfPageFormat format) =>
    format.width > format.height
    ? PdfOrientation.landscape
    : PdfOrientation.portrait;

const Color kPdfOrientationActiveColor = Color(0xFF1E3A8A);

/// Satu tombol orientasi (dipakai pemilih di atas preview).
///
/// Stateless: `selected` selalu berasal dari state pemanggil sehingga tidak
/// ada state duplikat di dalam kontrol.
class PdfOrientationChip extends StatelessWidget {
  final PdfOrientation value;
  final bool selected;
  final VoidCallback? onTap;

  const PdfOrientationChip({
    super.key,
    required this.value,
    required this.selected,
    required this.onTap,
  });

  IconData get _icon => value == PdfOrientation.portrait
      ? Icons.stay_current_portrait
      : Icons.stay_current_landscape;

  String get _label =>
      value == PdfOrientation.portrait ? 'Portrait' : 'Landscape';

  @override
  Widget build(BuildContext context) {
    final Color foreground = selected
        ? Colors.white
        : kPdfOrientationActiveColor;
    final Color background = selected
        ? kPdfOrientationActiveColor
        : Colors.white;

    return Semantics(
      button: true,
      selected: selected,
      label: 'Orientasi $_label',
      child: Material(
        color: background,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: selected ? kPdfOrientationActiveColor : Colors.grey.shade400,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          // InkWell dengan batas borderRadius; kontrol berada di luar PdfPreview
          // sehingga tidak ada konflik gesture dengan zoom/scroll preview.
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52, minWidth: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(_icon, size: 20, color: foreground),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      _label,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: foreground,
                        fontWeight: selected
                            ? FontWeight.bold
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                  if (selected) ...[
                    const SizedBox(width: 6),
                    Icon(Icons.check_circle, size: 18, color: foreground),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Pemilih orientasi di atas preview: dua tombol besar, sinkron dengan toolbar.
class PdfOrientationSelector extends StatelessWidget {
  static const Key portraitKey = Key('pdf-orientation-portrait');
  static const Key landscapeKey = Key('pdf-orientation-landscape');

  final PdfOrientation value;
  final ValueChanged<PdfOrientation> onChanged;
  final bool enabled;

  const PdfOrientationSelector({
    super.key,
    required this.value,
    required this.onChanged,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: PdfOrientationChip(
              key: portraitKey,
              value: PdfOrientation.portrait,
              selected: value == PdfOrientation.portrait,
              onTap: enabled ? () => onChanged(PdfOrientation.portrait) : null,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: PdfOrientationChip(
              key: landscapeKey,
              value: PdfOrientation.landscape,
              selected: value == PdfOrientation.landscape,
              onTap: enabled ? () => onChanged(PdfOrientation.landscape) : null,
            ),
          ),
        ),
      ],
    );
  }
}

/// Ikon orientasi pada toolbar bawah PdfPreview.
///
/// Hanya membaca [value] dan memanggil [onToggle]; tidak menyimpan state
/// sendiri sehingga selalu sinkron dengan pemilih di atas preview.
class PdfOrientationToolbarButton extends StatelessWidget {
  static const Key toolbarKey = Key('pdf-orientation-toolbar');

  final PdfOrientation value;
  final VoidCallback? onToggle;

  const PdfOrientationToolbarButton({
    super.key,
    required this.value,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final bool isLandscape = value == PdfOrientation.landscape;
    // Tooltip eksplisit + ikon berputar agar fungsi "tukar orientasi" jelas
    // tanpa ambiguitas, dan tidak bercampur dengan Print/Share bawaan.
    return IconButton(
      key: toolbarKey,
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      tooltip: isLandscape
          ? 'Ubah orientasi ke Portrait'
          : 'Ubah orientasi ke Landscape',
      icon: Icon(
        isLandscape ? Icons.screen_rotation : Icons.screen_rotation_alt,
      ),
      onPressed: onToggle,
    );
  }
}
