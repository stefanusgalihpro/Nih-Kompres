/// Formatter tanggal dan waktu lokal Indonesia (tanpa dependensi eksternal)
abstract final class DateFormatter {
  static const List<String> _indonesianMonths = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];

  /// Format: '25 Nov 2026, 10:15'
  static String format(DateTime dateTime) {
    final day = dateTime.day.toString().padLeft(2, '0');
    final monthIndex = (dateTime.month - 1).clamp(0, 11);
    final month = _indonesianMonths[monthIndex];
    final year = dateTime.year.toString();
    final hour = dateTime.hour.toString().padLeft(2, '0');
    final minute = dateTime.minute.toString().padLeft(2, '0');

    return '$day $month $year, $hour:$minute';
  }
}
