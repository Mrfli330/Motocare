import 'package:flutter/services.dart';

class Formatters {
  static String formatCurrency(int amount) {
    final formatted = formatNumber(amount);
    return 'Rp$formatted';
  }

  static String formatNumber(int number) {
    if (number == 0) return "0";
    final str = number.toString();
    final reg = RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))');
    return str.replaceAllMapped(reg, (Match m) => '${m[1]}.');
  }

  /// Alias untuk kompatibilitas dengan kode lama.
  static String formatNumberWithSeparator(String number) {
    if (number.isEmpty) return "";
    final cleaned = number.replaceAll('.', '').replaceAll(',', '');
    final val = int.tryParse(cleaned) ?? 0;
    if (cleaned.isEmpty) return "";
    return formatNumber(val);
  }

  static int parseNumber(String text) {
    final cleaned = text.replaceAll('.', '').replaceAll(',', '').trim();
    return int.tryParse(cleaned) ?? 0;
  }

  static String formatDate(String isoDate) {
    try {
      final parts = isoDate.split('T')[0].split('-');
      if (parts.length != 3) return isoDate;
      final year = int.parse(parts[0]);
      final month = int.parse(parts[1]);
      final day = int.parse(parts[2]);

      const months = [
        '',
        'Januari',
        'Februari',
        'Maret',
        'April',
        'Mei',
        'Juni',
        'Juli',
        'Agustus',
        'September',
        'Oktober',
        'November',
        'Desember',
      ];

      if (month < 1 || month > 12) return isoDate;
      return '$day ${months[month]} $year';
    } catch (e) {
      return isoDate;
    }
  }
}

class ThousandsSeparatorInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (newValue.text.isEmpty) {
      return newValue.copyWith(text: '');
    }

    final String newText = newValue.text
        .replaceAll('.', '')
        .replaceAll(',', '');

    if (int.tryParse(newText) == null) {
      return oldValue;
    }

    final val = int.parse(newText);
    final formatted = Formatters.formatNumber(val);

    // Pertahankan posisi kursor relatif dari kanan
    final oldSelectionFromEnd = oldValue.text.length - oldValue.selection.end;
    var newSelectionIndex = formatted.length - oldSelectionFromEnd;
    if (newSelectionIndex < 0) newSelectionIndex = 0;
    if (newSelectionIndex > formatted.length) {
      newSelectionIndex = formatted.length;
    }

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: newSelectionIndex),
    );
  }
}
