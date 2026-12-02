/// Utilitas format tanggal berbahasa Indonesia tanpa memerlukan init locale async.
class DateFormatter {
  DateFormatter._();

  static const List<String> _months = [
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

  static String formatShort(DateTime dateTime) {
    final local = dateTime.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    final month = _months[local.month - 1];
    final year = local.year;
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '$day $month $year, $hour:$minute';
  }

  static String formatDateOnly(DateTime dateTime) {
    final local = dateTime.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    final month = _months[local.month - 1];
    final year = local.year;
    return '$day $month $year';
  }

  /// Label pengelompokan riwayat pemindaian berdasarkan rentang waktu.
  static String groupLabel(DateTime dateTime, {DateTime? now}) {
    final ref = (now ?? DateTime.now()).toLocal();
    final local = dateTime.toLocal();
    final todayStart = DateTime(ref.year, ref.month, ref.day);
    final itemDay = DateTime(local.year, local.month, local.day);
    final diffDays = todayStart.difference(itemDay).inDays;

    if (diffDays <= 0) return 'Hari Ini';
    if (diffDays == 1) return 'Kemarin';
    if (diffDays <= 7) return '7 Hari Terakhir';
    if (local.year == ref.year && local.month == ref.month) return 'Bulan Ini';
    return '${_months[local.month - 1]} ${local.year}';
  }
}
