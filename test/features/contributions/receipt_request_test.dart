import 'package:flutter_test/flutter_test.dart';
import 'package:pozzo/features/contributions/domain/contributions.dart';
import 'package:pozzo/features/contributions/infrastructure/mappers/contribution_mappers.dart';

/// The body the app sends to register a receipt: what the member confirmed and, when the app read the
/// receipt, what it read, so the service sends any difference to the organizer's review.
void main() {
  ReceiptData receipt({ReadByApp? readByApp}) => ReceiptData(
    operationNumber: '04581273',
    payerName: null,
    payeeName: 'Anna Weber',
    amount: 150,
    paidAt: DateTime(2026, 11, 20),
    source: ReceiptSource.yape,
    readByApp: readByApp,
  );

  test('sends what the app read next to what the member confirmed', () {
    final body = ContributionMappers.receiptRequest(
      receipt(
        readByApp: ReadByApp(
          operationNumber: '04581273',
          payeeName: 'Anna Weber',
          amount: 100,
          paidAt: DateTime(2026, 11, 20),
        ),
      ),
    );

    expect(body['amount'], 150);
    expect(body['paidAt'], '2026-11-20');
    expect(body['source'], 'YAPE');
    expect(body['readByApp'], {
      'operationNumber': '04581273',
      'payeeName': 'Anna Weber',
      'amount': 100.0,
      'paidAt': '2026-11-20',
    });
  });

  test('a receipt typed by hand goes without read data', () {
    final body = ContributionMappers.receiptRequest(receipt());

    expect(body.containsKey('readByApp'), isTrue);
    expect(body['readByApp'], isNull);
  });
}
