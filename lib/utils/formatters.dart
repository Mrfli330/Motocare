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

  static const List<String> _months = [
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

  /// Parse string tanggal/waktu ISO menjadi DateTime zona waktu lokal perangkat.
  static DateTime? parseToLocal(String? iso) {
    if (iso == null || iso.trim().isEmpty) return null;
    final parsed = DateTime.tryParse(iso.trim());
    return parsed?.toLocal();
  }

  static String formatDate(String isoDate) {
    try {
      final trimmed = isoDate.trim();
      final hasTimeOrZone = trimmed.contains('T') ||
          trimmed.contains(' ') ||
          trimmed.endsWith('Z') ||
          trimmed.contains('+');
      if (hasTimeOrZone) {
        final local = DateTime.tryParse(trimmed)?.toLocal();
        if (local != null) {
          return '${local.day} ${_months[local.month]} ${local.year}';
        }
      }

      final parts = trimmed.split('T')[0].split('-');
      if (parts.length != 3) return isoDate;
      final year = int.parse(parts[0]);
      final month = int.parse(parts[1]);
      final day = int.parse(parts[2]);

      if (month < 1 || month > 12) return isoDate;
      return '$day ${_months[month]} $year';
    } catch (e) {
      return isoDate;
    }
  }

  /// Format jam (HH:mm) pada zona waktu lokal perangkat.
  static String formatTime(DateTime? dt) {
    if (dt == null) return '';
    final local = dt.toLocal();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  /// Format tanggal + jam lokal, mis. `14 Desember 2026 (22:15)`.
  static String formatDateTime(DateTime? dt) {
    if (dt == null) return '-';
    final local = dt.toLocal();
    final date = '${local.day} ${_months[local.month]} ${local.year}';
    return '$date (${formatTime(local)})';
  }

  /// Format string ISO tanggal/waktu ke tanggal + jam lokal.
  static String formatIsoDateTime(String? iso) {
    final local = parseToLocal(iso);
    if (local == null) return iso ?? '-';
    return formatDateTime(local);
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
