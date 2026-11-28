/// The code of an invitation link, as kerolabs.github.io/unirme/?c=JB7K4M, or null when [link] is not one.
/// Android hands the app either the whole link or only its path and query, so the host is checked only
/// when it comes.
String? invitationCodeOf(Uri link) {
  if (link.host.isNotEmpty && link.host != 'kerolabs.github.io') return null;
  if (!link.path.startsWith('/unirme')) return null;
  final code = (link.queryParameters['c'] ?? '').replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase();
  return code.isEmpty ? null : code;
}
