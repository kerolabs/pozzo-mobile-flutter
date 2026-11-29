import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pozzo/features/contributions/application/contribution_use_cases.dart';
import 'package:pozzo/features/contributions/domain/contributions.dart';
import 'package:pozzo/features/contributions/presentation/register/register_contribution_view_model.dart';

import 'support/contribution_fakes.dart';

/// C2: the member registers their contribution with the data of the receipt and keeps its photo. The app
/// reads the receipt; what the member writes or corrects goes with what was read, for the organizer to review.
void main() {
  late FakeContributionRepository repository;
  late FakeReceiptReader reader;
  final photo = Uint8List.fromList([1, 2, 3]);
  final paidAt = DateTime(2026, 11, 20);
  final fullRead = ReadReceipt(
    amount: 100,
    paidAt: paidAt,
    payeeName: 'Anna Weber',
    operationNumber: '04581273',
    source: ReceiptSource.yape,
  );

  setUp(() {
    repository = FakeContributionRepository();
    reader = FakeReceiptReader();
  });

  Future<RegisterContributionViewModel> loaded() async {
    final viewModel = RegisterContributionViewModel(
      getPotState: GetPotStateUseCase(repository: repository),
      readReceipt: ReadReceiptUseCase(reader: reader),
      registerContribution: RegisterContributionUseCase(repository: repository),
      attachReceiptImage: AttachReceiptImageUseCase(repository: repository),
      groupId: groupId,
    );
    addTearDown(viewModel.dispose);
    await settle();
    return viewModel;
  }

  void fill(RegisterContributionViewModel viewModel, {String amount = '100', String operation = '04581273'}) {
    viewModel
      ..onAmountChanged(amount)
      ..onPaidAtChanged(DateTime(2026, 11, 20))
      ..onOperationChanged(operation);
  }

  test('a photo that cannot be read opens the review with the payee of the group proposed', () async {
    final viewModel = await loaded();

    await viewModel.onImageChosen(photo);

    expect(viewModel.state.step, RegisterStep.review);
    expect(viewModel.state.form.payeeName, 'Anna Weber');
    expect(viewModel.state.readByApp, isNull);
    expect(viewModel.state.errorMessage, 'No pudimos leer el comprobante. Completa los datos a mano.');
  });

  test('the receipt read by the app fills the form and goes with what was read', () async {
    reader.answer = fullRead;
    final viewModel = await loaded();

    await viewModel.onImageChosen(photo, imagePath: 'receipt.jpg');

    expect(reader.paths, ['receipt.jpg']);
    expect(viewModel.state.showsReadData, isTrue);
    expect(viewModel.state.form.amount, '100');
    expect(viewModel.state.form.operationNumber, '04581273');
    expect(viewModel.state.errorMessage, isNull);
    expect(viewModel.state.matchesExpected, isTrue);

    await viewModel.confirm();

    expect(
      repository.registered.single.readByApp,
      ReadByApp(operationNumber: '04581273', payeeName: 'Anna Weber', amount: 100, paidAt: paidAt),
    );
  });

  test('a field corrected by hand travels with what was read, so the organizer reviews it', () async {
    reader.answer = fullRead;
    final viewModel = await loaded();
    await viewModel.onImageChosen(photo, imagePath: 'receipt.jpg');

    viewModel
      ..correct()
      ..onAmountChanged('150');
    expect(viewModel.state.showsReadData, isFalse);
    await viewModel.confirm();

    final sent = repository.registered.single;
    expect(sent.amount, 150);
    expect(sent.readByApp?.amount, 100);
  });

  test('a receipt read in part is completed by hand and goes without read data', () async {
    reader.answer = ReadReceipt(amount: 100, paidAt: paidAt, source: ReceiptSource.plin);
    final viewModel = await loaded();

    await viewModel.onImageChosen(photo, imagePath: 'receipt.jpg');

    expect(viewModel.state.readByApp, isNull);
    expect(viewModel.state.form.amount, '100');
    expect(viewModel.state.form.payeeName, 'Anna Weber');
    expect(viewModel.state.form.source, ReceiptSource.plin);

    viewModel.onOperationChanged('04581273');
    await viewModel.confirm();

    expect(repository.registered.single.readByApp, isNull);
  });

  test('a reader that fails lets the member write the data', () async {
    reader.error = Exception('ML Kit failed');
    final viewModel = await loaded();

    await viewModel.onImageChosen(photo, imagePath: 'receipt.jpg');

    expect(viewModel.state.step, RegisterStep.review);
    expect(viewModel.state.isReading, isFalse);
    expect(viewModel.state.errorMessage, 'No pudimos leer el comprobante. Completa los datos a mano.');
  });

  test('writing the data by hand drops what an earlier photo read', () async {
    reader.answer = fullRead;
    final viewModel = await loaded();
    await viewModel.onImageChosen(photo, imagePath: 'receipt.jpg');

    viewModel.enterManually();

    expect(viewModel.state.readByApp, isNull);
    expect(viewModel.state.image, isNull);
  });

  test('a receipt that matches what is expected is registered with its photo', () async {
    final viewModel = await loaded();
    await viewModel.onImageChosen(photo);
    fill(viewModel);

    expect(viewModel.state.matchesExpected, isTrue);
    await viewModel.confirm();

    final sent = repository.registered.single;
    expect(sent.amount, 100);
    expect(sent.payeeName, 'Anna Weber');
    expect(sent.operationNumber, '04581273');
    expect(repository.attachedImages.single, photo);
    expect(viewModel.state.step, RegisterStep.result);
    expect(viewModel.state.imageNotKept, isFalse);
  });

  test('the data written is trimmed before it is sent', () async {
    final viewModel = await loaded();
    viewModel.enterManually();
    fill(viewModel);
    viewModel.onPayeeChanged('  Anna Weber  ');

    await viewModel.confirm();

    expect(repository.registered.single.payeeName, 'Anna Weber');
  });

  test('another amount, a date after the cutoff or another payee does not match what is expected', () async {
    final viewModel = await loaded();
    viewModel.enterManually();
    fill(viewModel);

    viewModel.onAmountChanged('90');
    expect(viewModel.state.matchesExpected, isFalse);

    viewModel
      ..onAmountChanged('100')
      ..onPaidAtChanged(cutoff.add(const Duration(days: 1)));
    expect(viewModel.state.matchesExpected, isFalse);

    viewModel
      ..onPaidAtChanged(DateTime(2026, 11, 20))
      ..onPayeeChanged('Beltran Ramos');
    expect(viewModel.state.matchesExpected, isFalse);
  });

  test('an incomplete receipt is not sent', () async {
    final viewModel = await loaded();
    viewModel.enterManually();
    fill(viewModel, operation: '12');

    await viewModel.confirm();

    expect(repository.registered, isEmpty);
  });

  test('the contribution is kept when its photo cannot be saved', () async {
    repository.attachError = noConnection();
    final viewModel = await loaded();
    await viewModel.onImageChosen(photo);
    fill(viewModel);

    await viewModel.confirm();

    expect(viewModel.state.result, isNotNull);
    expect(viewModel.state.imageNotKept, isTrue);
    expect(viewModel.state.step, RegisterStep.result);
  });

  test('a rejected receipt shows the reason and keeps the data to try again', () async {
    repository.registerError = ruleBroken('OPERATION_ALREADY_USED', 'Ese comprobante ya fue usado en la junta.');
    final viewModel = await loaded();
    await viewModel.onImageChosen(photo);
    fill(viewModel);

    await viewModel.confirm();

    expect(viewModel.state.errorMessage, 'Ese comprobante ya fue usado en la junta.');
    expect(viewModel.state.result, isNull);
    expect(viewModel.state.step, RegisterStep.review);
    expect(viewModel.state.form.operationNumber, '04581273');
    expect(repository.attachedImages, isEmpty);
  });

  test('going back steps through the flow and leaves from the first step', () async {
    final viewModel = await loaded();
    viewModel.goTo(RegisterStep.review);

    expect(viewModel.back(), isTrue);
    expect(viewModel.state.step, RegisterStep.capture);
    expect(viewModel.back(), isTrue);
    expect(viewModel.back(), isFalse);
  });

  test('the payee matches without accents, case or the part the wallet hides', () {
    expect(namesMatch('ANNA WÉBER', 'Anna Weber'), isTrue);
    expect(namesMatch('Anna W*', 'Anna Weber'), isTrue);
    expect(namesMatch('Ana Weber', 'Anna Weber'), isFalse);
  });
}
