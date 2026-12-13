import 'dart:io';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

class ReportPdfViewScreen extends StatelessWidget {
  final String filePath;
  final String title;

  const ReportPdfViewScreen({
    super.key,
    required this.filePath,
    required this.title,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: PdfPreview(
        build: (format) => File(filePath).readAsBytes(),
        allowPrinting: true,
        allowSharing: true,
        canChangePageFormat: false,
        canChangeOrientation: false,
      ),
    );
  }
}
