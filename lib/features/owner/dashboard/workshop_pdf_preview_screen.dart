import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:motocare/data/models/user_model.dart';
import 'package:motocare/features/reports/pdf_service.dart' show PdfOrientation;
import 'package:motocare/features/reports/widgets/pdf_orientation_control.dart';
import 'package:motocare/utils/formatters.dart';
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

/// Layar preview PDF Laporan Bengkel untuk Owner.
/// Mengikuti pola fitur Preview PDF pada halaman User (PdfPreview + Simpan/Bagikan).
class WorkshopPdfPreviewScreen extends StatefulWidget {
  final Uint8List pdfBytes;
  final UserModel owner;
  final DateTime? startDate;
  final DateTime? endDate;
  final PdfOrientation orientation;
  final Future<Uint8List> Function(PdfOrientation orientation)?
  generateForOrientation;

  const WorkshopPdfPreviewScreen({
    super.key,
    required this.pdfBytes,
    required this.owner,
    this.startDate,
    this.endDate,
    this.orientation = PdfOrientation.portrait,
    this.generateForOrientation,
  });

  @override
  State<WorkshopPdfPreviewScreen> createState() =>
      _WorkshopPdfPreviewScreenState();
}

class _WorkshopPdfPreviewScreenState extends State<WorkshopPdfPreviewScreen> {
  late Uint8List _pdfBytes;
  bool _isSaving = false;
  bool _isSharing = false;
  bool _isGenerating = false;
  PdfOrientation _orientation = PdfOrientation.portrait;

  @override
  void initState() {
    super.initState();
    _pdfBytes = widget.pdfBytes;
    _orientation = widget.orientation;
  }

  Future<void> _setOrientation(PdfOrientation o) async {
    if (o == _orientation) return;
    final generator = widget.generateForOrientation;
    if (generator == null) {
      setState(() => _orientation = o);
      return;
    }
    setState(() {
      _isGenerating = true;
    });
    try {
      final bytes = await generator(o);
      if (!mounted) return;
      setState(() {
        _pdfBytes = bytes;
        _orientation = o;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal mengubah orientasi: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isGenerating = false);
    }
  }

  String _buildPdfFileName() {
    final now = DateTime.now();
    final dateStr =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    return 'Laporan_Bengkel_MotoCare_$dateStr.pdf';
  }

  Future<void> _savePdf() async {
    setState(() => _isSaving = true);
    try {
      final fileName = _buildPdfFileName();
      final String? selectedDirectory = await FilePicker.platform
          .getDirectoryPath();
      if (selectedDirectory == null) return; // user cancelled
      await File('$selectedDirectory/$fileName').writeAsBytes(_pdfBytes);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('PDF tersimpan di $selectedDirectory/$fileName'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Gagal menyimpan PDF: $e')));
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _sharePdf() async {
    setState(() => _isSharing = true);
    try {
      final dir = await getTemporaryDirectory();
      final fileName = _buildPdfFileName();
      final file = await File('${dir.path}/$fileName').writeAsBytes(_pdfBytes);
      await Share.shareXFiles([
        XFile(file.path, name: fileName),
      ], text: 'Laporan Analisis Bengkel MotoCare');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Gagal membagikan PDF: $e')));
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasPeriod = widget.startDate != null || widget.endDate != null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Pratinjau Laporan Bengkel'),
        backgroundColor: const Color(0xFF1E3A8A),
        foregroundColor: Colors.white,
      ),
      // SafeArea + Column: area info & pratinjau dapat di-scroll dengan tinggi
      // fleksibel mengikuti constraints layar, sedangkan Simpan/Bagikan PDF
      // berada di footer tetap agar selalu terlihat dan dapat ditekan.
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final double available = constraints.maxHeight;
                  final bool compact = available < 560;
                  final double previewHeight =
                      (available * (compact ? 0.52 : 0.62)).clamp(220.0, 560.0);
                  final double padding = compact ? 12.0 : 20.0;

                  return SingleChildScrollView(
                    padding: EdgeInsets.all(padding),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16.0),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Laporan Analisis Bengkel',
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF1E3A8A),
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Text('Pemilik: ${widget.owner.fullName}'),
                                if (hasPeriod)
                                  Text(
                                    'Periode: ${widget.startDate != null ? Formatters.formatDate(widget.startDate!.toIso8601String()) : 'Awal'} s/d ${widget.endDate != null ? Formatters.formatDate(widget.endDate!.toIso8601String()) : 'Sekarang'}',
                                  ),
                                Text(
                                  'Dibuat: ${Formatters.formatDate(DateTime.now().toIso8601String())}',
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        PdfOrientationSelector(
                          value: _orientation,
                          enabled: !_isGenerating,
                          onChanged: _setOrientation,
                        ),
                        const SizedBox(height: 12),
                        // Preview PDF: tinggi fleksibel sesuai ruang layar tersedia.
                        Container(
                          height: previewHeight,
                          decoration: BoxDecoration(
                            color: Colors.grey[200],
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.grey),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(11),
                            child: Stack(
                              children: [
                                PdfPreview(
                                  key: ValueKey(_orientation),
                                  build: (format) => _pdfBytes,
                                  initialPageFormat: pdfPageFormatFor(
                                    _orientation,
                                  ),
                                  allowPrinting: true,
                                  allowSharing: true,
                                  canChangeOrientation: false,
                                  canChangePageFormat: false,
                                  actions: [
                                    PdfOrientationToolbarButton(
                                      value: _orientation,
                                      onToggle: () {
                                        _setOrientation(
                                          _orientation ==
                                                  PdfOrientation.portrait
                                              ? PdfOrientation.landscape
                                              : PdfOrientation.portrait,
                                        );
                                      },
                                    ),
                                  ],
                                  actionBarTheme: const PdfActionBarTheme(
                                    backgroundColor: Color(0xFF1E3A8A),
                                    iconColor: Colors.white,
                                    actionSpacing: 12,
                                    alignment: WrapAlignment.center,
                                    runAlignment: WrapAlignment.center,
                                    elevation: 2,
                                  ),
                                  maxPageWidth: 520,
                                  onPageFormatChanged: (format) {
                                    final newOrientation = pdfOrientationOf(
                                      format,
                                    );
                                    if (_orientation != newOrientation) {
                                      _setOrientation(newOrientation);
                                    }
                                  },
                                ),
                                if (_isGenerating)
                                  Container(
                                    color: Colors.white.withAlpha(150),
                                    child: const Center(
                                      child: CircularProgressIndicator(),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            // Footer aksi: Simpan PDF & Bagikan PDF selalu terlihat dan utuh.
            Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: Colors.grey.shade300)),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final saveButton = OutlinedButton.icon(
                        onPressed: _isSaving ? null : _savePdf,
                        icon: _isSaving
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.save),
                        label: const Text('Simpan PDF'),
                      );
                      final shareButton = OutlinedButton.icon(
                        onPressed: _isSharing ? null : _sharePdf,
                        icon: _isSharing
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.share),
                        label: const Text('Bagikan PDF'),
                      );

                      // Pada layar sangat sempit (<320) tumpuk vertikal;
                      // selain itu jejer horizontal agar tinggi footer ringkas.
                      if (constraints.maxWidth < 320) {
                        return Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(width: double.infinity, child: saveButton),
                            const SizedBox(height: 8),
                            SizedBox(
                              width: double.infinity,
                              child: shareButton,
                            ),
                          ],
                        );
                      }

                      return Row(
                        children: [
                          Expanded(child: saveButton),
                          const SizedBox(width: 10),
                          Expanded(child: shareButton),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
