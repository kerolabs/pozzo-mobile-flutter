import 'package:flutter_test/flutter_test.dart';
import 'package:pozzo/features/contributions/domain/contributions.dart';

/// What the member and the organizer read for each field of a receipt that did not pass.
void main() {
  String label(String field) => Inconsistency(field: field, expected: '', found: '').label;

  test('names each field that does not match', () {
    expect(label('AMOUNT'), 'Monto distinto');
    expect(label('PAYEE'), 'Destinatario');
    expect(label('DATE'), 'Fuera de fecha');
  });

  test('names each field corrected after Pozzo read it', () {
    expect(label('EDITED_AMOUNT'), 'Monto corregido a mano');
    expect(label('EDITED_OPERATION'), 'Operación corregida a mano');
  });

  test('names the data typed by hand without Pozzo reading the receipt', () {
    expect(label('TYPED_BY_HAND'), 'Datos ingresados a mano');
  });
}
