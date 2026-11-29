import 'package:flutter_test/flutter_test.dart';
import 'package:pozzo/features/contributions/domain/contributions.dart';
import 'package:pozzo/features/contributions/infrastructure/ocr/receipt_text_parser.dart';

/// The four fields Pozzo checks, read from the text ML Kit finds in a receipt. The first cases are the ones
/// of the Kotlin application, so both apps read a receipt the same way.
void main() {
  test('reads a Yape receipt', () {
    const text = '''
¡Yapeaste!
S/ 300
Anna Weber
31 dic. 2026 - 07:42 p. m.
Nro. de celular *** *** 123
Destino: Yape
Nro. de operación
04581273''';

    final read = ReceiptTextParser.parse(text);

    expect(read.amount, 300);
    expect(read.paidAt, DateTime(2026, 12, 31));
    expect(read.payeeName, 'Anna Weber');
    expect(read.operationNumber, '04581273');
    expect(read.source, ReceiptSource.yape);
    expect(read.complete, isNotNull);
  });

  test('reads a Plin receipt with the recipient on its own line', () {
    const text = '''
Constancia de pago
S/ 1,250.50
Enviado a
Anna Weber R.
Fecha 05/01/2027
N.° de operación 05129846
plin''';

    final read = ReceiptTextParser.parse(text);

    expect(read.amount, 1250.5);
    expect(read.paidAt, DateTime(2027, 1, 5));
    expect(read.payeeName, 'Anna Weber R.');
    expect(read.operationNumber, '05129846');
    expect(read.source, ReceiptSource.plin);
  });

  test('leaves unknown fields empty', () {
    final read = ReceiptTextParser.parse('Gracias por tu compra');

    expect(read.amount, isNull);
    expect(read.paidAt, isNull);
    expect(read.operationNumber, isNull);
    expect(read.complete, isNull);
  });

  test('reads a bank transfer with the recipient after its label and a two digit year', () {
    const text = '''
Transferencia exitosa
Monto S/ 200.00
Destinatario: Sofia Gonzales
15/11/26
Operación: 123456789012''';

    final read = ReceiptTextParser.parse(text);

    expect(read.amount, 200);
    expect(read.payeeName, 'Sofia Gonzales');
    expect(read.paidAt, DateTime(2026, 11, 15));
    expect(read.operationNumber, '123456789012');
    expect(read.source, ReceiptSource.bank);
  });

  test('takes the largest amount and skips a phone number as operation', () {
    const text = '''
Comisión S/ 1.50
Total S/ 151.50
Para Anna Weber
Celular 987654321
Código 7788990''';

    final read = ReceiptTextParser.parse(text);

    expect(read.amount, 151.5);
    expect(read.operationNumber, '7788990');
  });

  test('does not take the wallet as the recipient', () {
    final read = ReceiptTextParser.parse('S/ 50\nDestino: Yape\nPlin');

    expect(read.payeeName, isNull);
  });

  test('a date that does not exist is left empty', () {
    final read = ReceiptTextParser.parse('S/ 50\n31/02/2026\nOperación 1234567');

    expect(read.paidAt, isNull);
  });
}
