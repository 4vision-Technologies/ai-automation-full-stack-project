/// Formatting + validation helpers shared across features.
library;

const List<String> _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

String formatTime(num seconds) {
  final total = seconds < 0 ? 0 : seconds.round();
  final m = total ~/ 60;
  final s = total % 60;
  return '$m:${s.toString().padLeft(2, '0')}';
}

String formatBytes(num bytes) {
  if (bytes <= 0) return '—';
  const units = ['B', 'KB', 'MB', 'GB'];
  var index = 0;
  var value = bytes.toDouble();
  while (value >= 1024 && index < units.length - 1) {
    value /= 1024;
    index++;
  }
  final rounded = value >= 100 || index == 0 ? value.round().toString() : value.toStringAsFixed(1);
  return '$rounded ${units[index]}';
}

String formatRelative(String? iso) {
  if (iso == null || iso.isEmpty) return '';
  final date = DateTime.tryParse(iso);
  if (date == null) return '';
  final diff = DateTime.now().difference(date);
  final mins = diff.inMinutes;
  if (mins < 1) return 'just now';
  if (mins < 60) return '${mins}m ago';
  final hours = diff.inHours;
  if (hours < 24) return '${hours}h ago';
  final days = diff.inDays;
  if (days < 7) return '${days}d ago';
  return '${_months[date.month - 1]} ${date.day}';
}

String formatShortDate(DateTime date) => '${_months[date.month - 1]} ${date.day}, ${date.year}';

const List<String> _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// Short weekday + date, e.g. `Sat, Dec 19`.
String formatWeekdayDate(DateTime date) => '${_weekdays[date.weekday - 1]}, ${_months[date.month - 1]} ${date.day}';

String formatClock(DateTime date) {
  final h = date.hour % 12 == 0 ? 12 : date.hour % 12;
  final m = date.minute.toString().padLeft(2, '0');
  return '$h:$m ${date.hour >= 12 ? 'PM' : 'AM'}';
}

final RegExp _urlScheme = RegExp(r'^https?://', caseSensitive: false);
final RegExp _domainPath = RegExp(r'^[\w.-]+\.[a-z]{2,}/', caseSensitive: false);

/// Accepts full URLs (`https://…`) or bare domains with a path (`youtube.com/@x`).
bool isValidReferenceUrl(String value) {
  final clean = value.trim();
  return _urlScheme.hasMatch(clean) || _domainPath.hasMatch(clean);
}

String normalizeUrl(String value) {
  final clean = value.trim();
  return _urlScheme.hasMatch(clean) ? clean : 'https://$clean';
}

/// Detects the platform bucket from a public URL.
String detectPlatform(String url) {
  final value = url.toLowerCase();
  if (value.contains('youtube.com') || value.contains('youtu.be')) return 'youtube';
  if (value.contains('tiktok.com')) return 'tiktok';
  if (value.contains('instagram.com')) return 'instagram';
  if (value.contains('facebook.com') || value.contains('fb.watch')) return 'facebook';
  return 'other';
}

String platformLabel(String platform) {
  switch (platform) {
    case 'youtube':
      return 'YouTube';
    case 'tiktok':
      return 'TikTok';
    case 'instagram':
      return 'Instagram';
    case 'facebook':
      return 'Facebook';
    default:
      return 'Web';
  }
}

String capitalize(String value) {
  if (value.isEmpty) return value;
  return value[0].toUpperCase() + value.substring(1);
}

/// Truncates text to [max] characters with an ellipsis.
String truncate(String value, int max) {
  if (value.length <= max) return value;
  return '${value.substring(0, max - 1).trimRight()}…';
}
