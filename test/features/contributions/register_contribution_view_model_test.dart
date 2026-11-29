import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pozzo/features/contributions/application/contribution_use_cases.dart';
import 'package:pozzo/features/contributions/presentation/register/register_contribution_view_model.dart';

import 'support/contribution_fakes.dart';

/// C2: the member registers their contribution with the data of the receipt and keeps its photo.
void main() {
  late FakeContributionRepository repository;
  final photo = Uint8List.fromList([1, 2, 3]);

  setUp(() => repository = FakeContributionRepository());

  Future<RegisterContributionViewModel> loaded() async {
    final viewModel = RegisterContributionViewModel(
      getPotState: GetPotStateUseCase(repository: repository),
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

  test('the photo opens the review with the payee of the group proposed', () async {
    final viewModel = await loaded();

    viewModel.onImageChosen(photo);

    expect(viewModel.state.step, RegisterStep.review);
    expect(viewModel.state.form.payeeName, 'Anna Weber');
  });

  test('a receipt that matches what is expected is registered with its photo', () async {
    final viewModel = await loaded();
    viewModel.onImageChosen(photo);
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
    viewModel.onImageChosen(photo);
    fill(viewModel);

    await viewModel.confirm();

    expect(viewModel.state.result, isNotNull);
    expect(viewModel.state.imageNotKept, isTrue);
    expect(viewModel.state.step, RegisterStep.result);
  });

  test('a rejected receipt shows the reason and keeps the data to try again', () async {
    repository.registerError = ruleBroken('OPERATION_ALREADY_USED', 'Ese comprobante ya fue usado en la junta.');
    final viewModel = await loaded();
    viewModel.onImageChosen(photo);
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
