const weekdayShort = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const weekdayLong = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday'
];
const monthShort = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
];

String formatBytes(int bytes) {
  if (bytes <= 0) return '0 B';
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  double v = bytes.toDouble();
  int i = 0;
  while (v >= 1024 && i < units.length - 1) {
    v /= 1024;
    i++;
  }
  final s = (v >= 100 || i == 0) ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
  return '$s ${units[i]}';
}

String formatTime(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final m = d.minute.toString().padLeft(2, '0');
  return '$h:$m ${d.hour < 12 ? 'AM' : 'PM'}';
}

String formatDate(DateTime d) =>
    '${weekdayShort[d.weekday - 1]}, ${d.day} ${monthShort[d.month - 1]} ${d.year}';

String formatWhen(DateTime d) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(d.year, d.month, d.day);
  final diff = day.difference(today).inDays;
  if (diff == 0) return 'Today, ${formatTime(d)}';
  if (diff == 1) return 'Tomorrow, ${formatTime(d)}';
  if (diff == -1) return 'Yesterday, ${formatTime(d)}';
  if (diff > 1 && diff < 7) return '${weekdayLong[d.weekday - 1]}, ${formatTime(d)}';
  return '${d.day} ${monthShort[d.month - 1]} ${d.year}, ${formatTime(d)}';
}

String formatAgo(DateTime d) {
  final days = DateTime.now().difference(d).inDays;
  if (days < 1) return 'today';
  if (days < 30) return '$days days ago';
  if (days < 365) return '${days ~/ 30} months ago';
  return '${days ~/ 365}+ years ago';
}
