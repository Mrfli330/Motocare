import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:motocare/data/models/maintenance_record_model.dart';
import 'package:motocare/data/models/report_model.dart';
import 'package:motocare/data/models/user_model.dart';
import 'package:motocare/data/repositories/report_repository.dart';
import 'package:motocare/features/reports/pdf_service.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:motocare/features/reports/report_options_screen.dart';
import 'package:motocare/features/reports/word_service.dart';
import 'package:motocare/features/reports/excel_service.dart';
import 'package:motocare/features/reports/report_storage.dart';
import 'package:motocare/features/reports/widgets/pdf_orientation_control.dart';
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

/// Format ekspor laporan yang dipilih pengguna.
enum ExportFormat { pdf, docx, xlsx }

/// Layar pratinjau PDF laporan MotoCare.
class ReportViewerScreen extends StatefulWidget {
  final UserModel user;
  final List<MaintenanceRecord> records;
  final ReportType reportType;
  final String vehicleName;
  final String licensePlate;
  final DateTime? startDate;
  final DateTime? endDate;

  const ReportViewerScreen({
    super.key,
    required this.user,
    required this.records,
    required this.reportType,
    this.vehicleName = '',
    this.licensePlate = '',
    this.startDate,
    this.endDate,
  });

  @override
  State<ReportViewerScreen> createState() => _ReportViewerScreenState();
}

class _ReportViewerScreenState extends State<ReportViewerScreen> {
  final ReportRepository _reportRepo = ReportRepository();
  final ReportStorage _storage = ReportStorage.instance;

  bool _isGenerating = false;
  Uint8List? _pdfBytes;
  Uint8List? _docxBytes;
  Uint8List? _xlsxBytes;
  bool _persisted = false;
  String? _errorMessage;
  ExportFormat _selectedFormat = ExportFormat.pdf;
  PdfOrientation _orientation = PdfOrientation.portrait;

  /// Satu sumber state orientasi. Memperbarui state dan segera membuat ulang
  /// PDF (bukan hanya ikon): format halaman di `PdfPreview` ikut berubah.
  void _setOrientation(PdfOrientation o) {
    if (_orientation == o) return;
    setState(() => _orientation = o);
    _generatePdf();
  }

  @override
  void initState() {
    super.initState();
    // Auto-generate PDF when screen opens
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _generatePdf();
    });
  }

  Future<void> _generatePdf() async {
    if (widget.records.isEmpty) {
      if (mounted) {
        setState(() => _errorMessage = 'Tidak ada data untuk membuat laporan.');
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Tidak ada data untuk membuat laporan.'),
          ),
        );
      }
      return;
    }
    setState(() {
      _isGenerating = true;
      _errorMessage = null;
    });
    try {
      final PdfService pdfService = PdfService();
      Uint8List bytes;
      if (widget.reportType == ReportType.serviceHistory) {
        bytes = await pdfService.generateServiceHistoryReport(
          user: widget.user,
          records: widget.records,
          vehicleName: widget.vehicleName.isEmpty ? null : widget.vehicleName,
          licensePlate: widget.licensePlate.isEmpty
              ? null
              : widget.licensePlate,
          startDate: widget.startDate,
          endDate: widget.endDate,
          orientation: _orientation,
        );
      } else {
        bytes = await pdfService.generateExpenseReport(
          user: widget.user,
          records: widget.records,
          vehicleName: widget.vehicleName.isEmpty ? null : widget.vehicleName,
          licensePlate: widget.licensePlate.isEmpty
              ? null
              : widget.licensePlate,
          startDate: widget.startDate,
          endDate: widget.endDate,
          orientation: _orientation,
        );
      }

      if (bytes.isEmpty) {
        throw Exception('PDF yang dihasilkan kosong.');
      }

      if (!mounted) return;
      setState(() {
        _pdfBytes = bytes;
        _errorMessage = null;
      });
      _saveToHistory(); // Simpan ke riwayat setelah PDF dibuat
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('PDF berhasil dibuat.')));
    } catch (e) {
      if (!mounted) return;
      // Tampilkan error di area preview (bukan hanya snackbar sementara) agar
      // pengguna tahu generate gagal dan bisa menekan "Coba Lagi".
      setState(() => _errorMessage = 'Gagal membuat PDF: $e');
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Gagal membuat PDF: $e')));
    } finally {
      if (mounted) setState(() => _isGenerating = false);
    }
  }

  Future<void> _generateWord() async {
    if (_docxBytes != null) return;
    setState(() => _isGenerating = true);
    try {
      final templateData = await rootBundle.load('assets/report_template.docx');
      final WordService wordService = WordService(
        templateData.buffer.asUint8List(),
      );
      Uint8List? bytes;
      if (widget.reportType == ReportType.serviceHistory) {
        bytes = await wordService.generateServiceHistoryReport(
          user: widget.user,
          records: widget.records,
          vehicleName: widget.vehicleName.isEmpty ? null : widget.vehicleName,
          licensePlate: widget.licensePlate.isEmpty
              ? null
              : widget.licensePlate,
          startDate: widget.startDate,
          endDate: widget.endDate,
        );
      } else {
        bytes = await wordService.generateExpenseReport(
          user: widget.user,
          records: widget.records,
          vehicleName: widget.vehicleName.isEmpty ? null : widget.vehicleName,
          licensePlate: widget.licensePlate.isEmpty
              ? null
              : widget.licensePlate,
          startDate: widget.startDate,
          endDate: widget.endDate,
        );
      }
      if (bytes != null) setState(() => _docxBytes = bytes);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Gagal buat DOCX: $e')));
      }
    } finally {
      if (mounted) setState(() => _isGenerating = false);
    }
  }

  Future<void> _generateExcel() async {
    if (_xlsxBytes != null) return;
    setState(() => _isGenerating = true);
    try {
      final ExcelService excelService = ExcelService();
      Uint8List? bytes;
      if (widget.reportType == ReportType.serviceHistory) {
        bytes = excelService.generateServiceHistoryReport(
          user: widget.user,
          records: widget.records,
          vehicleName: widget.vehicleName.isEmpty ? null : widget.vehicleName,
          licensePlate: widget.licensePlate.isEmpty
              ? null
              : widget.licensePlate,
          startDate: widget.startDate,
          endDate: widget.endDate,
        );
      } else {
        bytes = excelService.generateExpenseReport(
          user: widget.user,
          records: widget.records,
          vehicleName: widget.vehicleName.isEmpty ? null : widget.vehicleName,
          licensePlate: widget.licensePlate.isEmpty
              ? null
              : widget.licensePlate,
          startDate: widget.startDate,
          endDate: widget.endDate,
        );
      }
      setState(() => _xlsxBytes = bytes);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Gagal buat XLSX: $e')));
      }
    } finally {
      if (mounted) setState(() => _isGenerating = false);
    }
  }

  Future<void> _saveDocx() async {
    if (_docxBytes == null) await _generateWord();
    if (!mounted || _docxBytes == null) return;
    try {
      final fileName =
          'motocare_${widget.reportType.label.toLowerCase().replaceAll(' ', '_')}.docx';
      final String? selectedDirectory = await FilePicker.platform
          .getDirectoryPath();
      if (selectedDirectory == null) return;
      await File('$selectedDirectory/$fileName').writeAsBytes(_docxBytes!);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('DOCX tersimpan.')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Gagal simpan DOCX: $e')));
      }
    }
  }

  Future<void> _shareDocx() async {
    if (_docxBytes == null) await _generateWord();
    if (!mounted || _docxBytes == null) return;
    try {
      final dir = await getTemporaryDirectory();
      final fileName =
          'motocare_${widget.reportType.label.toLowerCase().replaceAll(' ', '_')}.docx';
      final file = await File('${dir.path}/$fileName')
          .writeAsBytes(_docxBytes!);
      await Share.shareXFiles([
        XFile(file.path, name: fileName),
      ], text: 'Bagikan laporan DOCX');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Gagal bagikan DOCX: $e')));
      }
    }
  }

  Future<void> _saveXlsx() async {
    if (_xlsxBytes == null) await _generateExcel();
    if (!mounted || _xlsxBytes == null) return;
    try {
      final fileName =
          'motocare_${widget.reportType.label.toLowerCase().replaceAll(' ', '_')}.xlsx';
      final String? selectedDirectory = await FilePicker.platform
          .getDirectoryPath();
      if (selectedDirectory == null) return;
      await File('$selectedDirectory/$fileName').writeAsBytes(_xlsxBytes!);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('XLSX tersimpan.')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Gagal simpan XLSX: $e')));
      }
    }
  }

  Future<void> _shareXlsx() async {
    if (_xlsxBytes == null) await _generateExcel();
    if (!mounted || _xlsxBytes == null) return;
    try {
      final dir = await getTemporaryDirectory();
      final fileName =
          'motocare_${widget.reportType.label.toLowerCase().replaceAll(' ', '_')}.xlsx';
      final file = await File('${dir.path}/$fileName')
          .writeAsBytes(_xlsxBytes!);
      await Share.shareXFiles([
        XFile(file.path, name: fileName),
      ], text: 'Bagikan laporan XLSX');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Gagal bagikan XLSX: $e')));
      }
    }
  }

  /// Membuat ulang file format aktif dari dropdown.
  Future<void> _generateActiveFormat() async {
    switch (_selectedFormat) {
      case ExportFormat.pdf:
        return _generatePdf();
      case ExportFormat.docx:
        return _generateWord();
      case ExportFormat.xlsx:
        return _generateExcel();
    }
  }

  /// Bytes siap disimpan/bagikan untuk format terpilih; trigger generate bila
  /// belum ada. Dipakai footer Simpan/Bagikan agar benar-benar mengikuti
  /// format dari dropdown (bukan hanya label).
  Future<Uint8List?> _ensureBytes(ExportFormat target) async {
    switch (target) {
      case ExportFormat.pdf:
        if (_pdfBytes == null) await _generatePdf();
        return _pdfBytes;
      case ExportFormat.docx:
        if (_docxBytes == null) await _generateWord();
        return _docxBytes;
      case ExportFormat.xlsx:
        if (_xlsxBytes == null) await _generateExcel();
        return _xlsxBytes;
    }
  }

  /// Simpan sesuai format terpilih.
  Future<void> _saveSelected() async {
    final target = _selectedFormat;
    final bytes = await _ensureBytes(target);
    if (!mounted) return;
    if (bytes == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal membuat file ${_formatLabel(target)}.')),
      );
      return;
    }
    if (target == ExportFormat.pdf) {
      // PDF juga tercatat di riwayat; delegasi ke jalur PDF yang sudah ada.
      await _savePdf();
    } else if (target == ExportFormat.docx) {
      await _saveDocx();
    } else {
      await _saveXlsx();
    }
  }

  /// Bagikan sesuai format terpilih.
  Future<void> _shareSelected() async {
    final target = _selectedFormat;
    final bytes = await _ensureBytes(target);
    if (!mounted) return;
    if (bytes == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal membuat file ${_formatLabel(target)}.')),
      );
      return;
    }
    if (target == ExportFormat.pdf) {
      await _sharePdf();
    } else if (target == ExportFormat.docx) {
      await _shareDocx();
    } else {
      await _shareXlsx();
    }
  }

  Future<void> _saveToHistory() async {
    if (_pdfBytes == null || _persisted) return;
    try {
      final fileName = 'report_${DateTime.now().millisecondsSinceEpoch}.pdf';
      final path = await _storage.savePdf(_pdfBytes!, fileName);
      final report = ReportModel(
        userId: widget.user.id!,
        title: '${widget.reportType.label} - ${DateTime.now().year}',
        reportType: widget.reportType.name,
        filePath: path,
        createdAt: DateTime.now().toIso8601String(),
        startDate: widget.startDate?.toIso8601String(),
        endDate: widget.endDate?.toIso8601String(),
      );
      await _reportRepo.insert(report);
      if (mounted) setState(() => _persisted = true);
    } catch (e) {
      // Abaikan error saat menyimpan ke riwayat.
    }
  }

  Future<void> _savePdf() async {
    await _saveToHistory();
    if (!mounted) return;
    if (_pdfBytes == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Generate laporan terlebih dahulu.')),
      );
      return;
    }
    try {
      final fileName =
          'motocare_${widget.reportType.label.toLowerCase().replaceAll(' ', '_')}.pdf';
      final String? selectedDirectory = await FilePicker.platform
          .getDirectoryPath();
      if (selectedDirectory == null) return; // user cancelled
      await File('$selectedDirectory/$fileName').writeAsBytes(_pdfBytes!);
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
    }
  }

  Future<void> _sharePdf() async {
    if (_pdfBytes == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Generate laporan terlebih dahulu.')),
      );
      return;
    }
    try {
      final dir = await getTemporaryDirectory();
      final fileName =
          'motocare_${widget.reportType.label.toLowerCase().replaceAll(' ', '_')}.pdf';
      final file = await File('${dir.path}/$fileName').writeAsBytes(_pdfBytes!);
      await Share.shareXFiles([
        XFile(file.path, name: fileName),
      ], text: 'Bagikan laporan Anda');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Gagal berbagi PDF: $e')));
    }
  }

  /// Area preview PDF. Satu-satunya pemegang [PdfPreview] di layar ini:
  /// tidak pernah di-destroy saat orientasi berganti (kontrol preview tampil
  /// overlay progres), sehingga format halaman tak ter-reset. Pemilih
  /// orientasi di atas ([PdfOrientationSelector]) dan ikon di toolbar
  /// ([PdfOrientationToolbarButton]) sama-sama membaca `_orientation`.
  Widget _buildPreviewArea() {
    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error, color: Colors.red, size: 48),
                const SizedBox(height: 12),
                Text(_errorMessage!, textAlign: TextAlign.center),
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  onPressed: _generatePdf,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Coba Lagi'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (_pdfBytes == null) {
      if (_isGenerating) {
        return const Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 12),
              Text('Sedang membuat laporan PDF...'),
            ],
          ),
        );
      }
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.picture_as_pdf, size: 64, color: Colors.grey),
            SizedBox(height: 12),
            Text('Preview PDF belum tersedia'),
          ],
        ),
      );
    }

    return Stack(
      children: [
        PdfPreview(
          // Key per orientasi: state preview (zoom/scroll) direset dan
          // `initialPageFormat` dipakai saat initState. Tanpa key,
          // `didUpdateWidget` akan memakai format lama dan halaman tidak
          // berpindah orientasi.
          key: ValueKey(_orientation),
          build: (format) => _pdfBytes!,
          initialPageFormat: pdfPageFormatFor(_orientation),
          allowPrinting: true,
          allowSharing: true,
          canChangeOrientation: false,
          canChangePageFormat: false,
          actions: [
            PdfOrientationToolbarButton(
              value: _orientation,
              onToggle: () {
                _setOrientation(
                  _orientation == PdfOrientation.portrait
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
          // Feedback dari `PdfPreview` (mis. tombol print yang menyesuaikan
          // format) di-alirkan balik ke sumber state tunggal.
          onPageFormatChanged: (format) {
            final newOrientation = pdfOrientationOf(format);
            if (_orientation != newOrientation) {
              setState(() => _orientation = newOrientation);
              _generatePdf();
            }
          },
        ),
        if (_isGenerating)
          Container(
            color: Colors.white.withAlpha(150),
            child: const Center(child: CircularProgressIndicator()),
          ),
      ],
    );
  }

  /// Label untuk dropdown format ekspor.
  String _formatLabel(ExportFormat format) {
    switch (format) {
      case ExportFormat.pdf:
        return 'PDF';
      case ExportFormat.docx:
        return 'Word (DOCX)';
      case ExportFormat.xlsx:
        return 'Excel (XLSX)';
    }
  }

  IconData _formatIcon(ExportFormat format) {
    switch (format) {
      case ExportFormat.pdf:
        return Icons.picture_as_pdf_outlined;
      case ExportFormat.docx:
        return Icons.description_outlined;
      case ExportFormat.xlsx:
        return Icons.table_chart_outlined;
    }
  }

  /// Pilihan satu format ekspor: menentukan format file yang benar-benar
  /// dihasilkan oleh [Simpan]/[Bagikan], bukan hanya label tombol.
  Widget _buildExportFormatDropdown() {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<ExportFormat>(
                initialValue: _selectedFormat,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Format Ekspor',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.file_download_outlined),
                ),
                items: ExportFormat.values
                    .map(
                      (f) => DropdownMenuItem(
                        value: f,
                        child: Row(
                          children: [
                            Icon(_formatIcon(f), size: 20),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                _formatLabel(f),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value == null) return;
                  setState(() => _selectedFormat = value);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Pratinjau Laporan')),
      // SafeArea + Column: konten bisa di-scroll, tombol aksi tetap di footer
      // sehingga selalu terlihat dan dapat ditekan pada layar pendek sekalipun.
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final double available = constraints.maxHeight;
                  final bool compact = available < 640;
                  final double previewHeight =
                      (available * (compact ? 0.45 : 0.55)).clamp(220.0, 520.0);
                  final double padding = compact ? 12.0 : 24.0;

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
                                Text(
                                  widget.reportType.label,
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                if (widget.vehicleName.isNotEmpty)
                                  Text('Kendaraan: ${widget.vehicleName}'),
                                if (widget.licensePlate.isNotEmpty)
                                  Text('No. Polisi: ${widget.licensePlate}'),
                                Text(
                                  'Jumlah Catatan: ${widget.records.length}',
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        _buildExportFormatDropdown(),
                        const SizedBox(height: 12),
                        // Orientasi hanya relevan untuk format PDF.
                        // Kontrol orientasi hanya relevan untuk format PDF —
                        // disembunyikan saat DOCX/XLSX dipilih.
                        if (_selectedFormat == ExportFormat.pdf) ...[
                          PdfOrientationSelector(
                            value: _orientation,
                            enabled: !_isGenerating,
                            onChanged: _setOrientation,
                          ),
                          const SizedBox(height: 12),
                        ],
                        // Preview PDF: tinggi fleksibel sesuai constraints.
                        Container(
                          height: previewHeight,
                          decoration: BoxDecoration(
                            color: Colors.grey[200],
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.grey),
                          ),
                          child: _buildPreviewArea(),
                        ),
                        SizedBox(height: compact ? 16.0 : 24.0),
                      ],
                    ),
                  );
                },
              ),
            ),
            // Footer aksi: Simpan/Bagikan selalu terlihat, tidak terpotong.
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
                      // Tombol Generate membuat ulang file format aktif.
                      final generateButton = ElevatedButton(
                        onPressed: _isGenerating ? null : _generateActiveFormat,
                        child: _isGenerating
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(
                                'Generate Laporan ${_formatLabel(_selectedFormat)}',
                              ),
                      );
                      final saveButton = OutlinedButton.icon(
                        onPressed: _isGenerating ? null : _saveSelected,
                        icon: const Icon(Icons.save),
                        label: Text('Simpan ${_formatLabel(_selectedFormat)}'),
                      );
                      final shareButton = OutlinedButton.icon(
                        onPressed: _isGenerating ? null : _shareSelected,
                        icon: const Icon(Icons.share),
                        label: Text('Bagikan ${_formatLabel(_selectedFormat)}'),
                      );

                      final bool wide = constraints.maxWidth >= 400;
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: double.infinity,
                            child: generateButton,
                          ),
                          const SizedBox(height: 8),
                          if (wide)
                            Row(
                              children: [
                                Expanded(child: saveButton),
                                const SizedBox(width: 8),
                                Expanded(child: shareButton),
                              ],
                            )
                          else ...[
                            SizedBox(width: double.infinity, child: saveButton),
                            const SizedBox(height: 8),
                            SizedBox(
                              width: double.infinity,
                              child: shareButton,
                            ),
                          ],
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
