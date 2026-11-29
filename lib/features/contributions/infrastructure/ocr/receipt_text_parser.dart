import 'package:pozzo/features/contributions/domain/contributions.dart';

/// Finds the four fields Pozzo checks in the text of a Yape, Plin or bank receipt: amount, date, recipient
/// and operation number. It is deliberately forgiving: the member confirms every field and can correct it,
/// which sends the contribution to the organizer's review.
///
/// It follows the parser of the Kotlin application, so both read a receipt the same way.
class ReceiptTextParser {
  const ReceiptTextParser._();

  static const _months = {
    'ene': 1,
    'feb': 2,
    'mar': 3,
    'abr': 4,
    'may': 5,
    'jun': 6,
    'jul': 7,
    'ago': 8,
    'set': 9,
    'sep': 9,
    'oct': 10,
    'nov': 11,
    'dic': 12,
  };

  static final _amountPattern = RegExp(r'S/\s*([0-9]{1,3}(?:[,\s][0-9]{3})*(?:\.[0-9]{1,2})?|[0-9]+(?:\.[0-9]{1,2})?)');
  static final _wordDatePattern = RegExp(
    r'(\d{1,2})\s+(?:de\s+)?([a-záéíóú]{3})[a-záéíóú]*\.?\s+(?:de\s+)?(\d{4})',
    caseSensitive: false,
  );
  static final _numericDatePattern = RegExp(r'(\d{1,2})/(\d{1,2})/(\d{2,4})');
  static final _operationDigits = RegExp(r'\d{6,12}');
  static const _payeeLabels = ['enviado a', 'destino', 'para', 'destinatario', 'beneficiario', 'a nombre de'];

  /// Words that follow a payee label but name the wallet or the bank, not the person ("Destino: Yape").
  static const _notPayees = ['yape', 'plin', 'bcp', 'interbank', 'bbva', 'scotiabank', 'banco', 'celular'];

  static ReadReceipt parse(String text) {
    final lines = text.split('\n').map((line) => line.trim()).where((line) => line.isNotEmpty).toList();
    final lower = text.toLowerCase();
    return ReadReceipt(
      amount: _amountOf(text),
      paidAt: _dateOf(text),
      payeeName: _payeeOf(lines),
      operationNumber: _operationOf(lines),
      source: lower.contains('yape')
          ? ReceiptSource.yape
          : lower.contains('plin')
          ? ReceiptSource.plin
          : lines.isNotEmpty
          ? ReceiptSource.bank
          : null,
    );
  }

  static double? _amountOf(String text) {
    double? highest;
    for (final match in _amountPattern.allMatches(text)) {
      final value = double.tryParse(match.group(1)!.replaceAll(',', '').replaceAll(RegExp(r'\s'), ''));
      if (value != null && (highest == null || value > highest)) highest = value;
    }
    return highest;
  }

  static DateTime? _dateOf(String text) {
    final words = _wordDatePattern.firstMatch(text);
    if (words != null) {
      final month = _months[words.group(2)!.toLowerCase().substring(0, 3)];
      if (month != null) return _validDate(int.parse(words.group(3)!), month, int.parse(words.group(1)!));
    }
    final numbers = _numericDatePattern.firstMatch(text);
    if (numbers != null) {
      final year = int.parse(numbers.group(3)!);
      return _validDate(year < 100 ? 2000 + year : year, int.parse(numbers.group(2)!), int.parse(numbers.group(1)!));
    }
    return null;
  }

  /// The date, or null when the day or the month does not exist (DateTime would roll it over).
  static DateTime? _validDate(int year, int month, int day) {
    final date = DateTime(year, month, day);
    return date.year == year && date.month == month && date.day == day ? date : null;
  }

  static String? _operationOf(List<String> lines) {
    final index = lines.indexWhere((line) => line.toLowerCase().contains('operaci'));
    if (index >= 0) {
      final sameLine = _operationDigits.firstMatch(lines[index])?.group(0);
      if (sameLine != null) return sameLine;
      if (index + 1 < lines.length) {
        final next = _operationDigits.firstMatch(lines[index + 1])?.group(0);
        if (next != null) return next;
      }
    }
    // Without a label, the longest run of digits that is not a phone number.
    String? longest;
    for (final line in lines) {
      for (final match in _operationDigits.allMatches(line)) {
        final digits = match.group(0)!;
        final isPhone = digits.length == 9 && digits.startsWith('9');
        if (!isPhone && (longest == null || digits.length > longest.length)) longest = digits;
      }
    }
    return longest;
  }

  static String? _payeeOf(List<String> lines) {
    for (var index = 0; index < lines.length; index++) {
      final line = lines[index];
      final lower = line.toLowerCase();
      final label = _payeeLabels.where(lower.startsWith).firstOrNull;
      if (label == null) continue;
      final rest = line.substring(label.length).replaceAll(RegExp(r'^[\s:]+|[\s:]+$'), '');
      final candidate = rest.length >= 3 ? rest : (index + 1 < lines.length ? lines[index + 1] : '');
      if (_looksLikeName(candidate)) return candidate;
    }
    // Yape shows the recipient without a label, on the line right after the amount.
    final amountLine = lines.indexWhere(_amountPattern.hasMatch);
    if (amountLine < 0) return null;
    return lines.skip(amountLine + 1).take(2).where(_looksLikeName).firstOrNull;
  }

  static bool _looksLikeName(String value) {
    final lower = value.toLowerCase();
    final letters = RegExp(r'[a-záéíóúñü]', caseSensitive: false).allMatches(value).length;
    return letters >= 3 &&
        !RegExp(r'\d').hasMatch(value) &&
        !_notPayees.any((word) => lower == word || lower.startsWith('$word ')) &&
        !_payeeLabels.any(lower.startsWith) &&
        !lower.contains('operaci');
  }
}
