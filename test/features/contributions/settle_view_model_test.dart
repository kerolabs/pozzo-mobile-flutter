import 'package:flutter_test/flutter_test.dart';
import 'package:pozzo/features/contributions/application/contribution_use_cases.dart';
import 'package:pozzo/features/contributions/domain/contributions.dart';
import 'package:pozzo/features/contributions/presentation/organizer/organizer_view_models.dart';
import 'package:pozzo/features/savings_groups/application/group_use_cases.dart';

import 'support/contribution_fakes.dart';

/// C11 and C12: the organizer registers cash or a coverage for another member. A cash amount other than
/// what is owed only travels as confirmed when the organizer confirmed it (US27).
void main() {
  late FakeContributionRepository repository;

  setUp(() {
    // Sofia owes S/ 80 after the credit of an auction, and she is the only one still to pay.
    repository = FakeContributionRepository(
      currentPeriod: samplePeriod(
        members: [
          member('m-anna', 'Anna Weber', state: ContributionState.validated, isMe: true, collects: true),
          member('m-sofia', 'Sofia Gonzales', amount: 80),
          member('m-luis', 'Luis Rojas', state: ContributionState.validated),
        ],
      ),
    );
  });

  Future<SettleViewModel> loaded() async {
    final viewModel = SettleViewModel(
      getPotState: GetPotStateUseCase(repository: repository),
      registerCash: RegisterCashUseCase(repository: repository),
      registerCoverage: RegisterCoverageUseCase(repository: repository),
      getMemberPhotos: GetMemberPhotosUseCase(repository: FakeSavingsGroupRepository()),
      groupId: groupId,
    );
    addTearDown(viewModel.dispose);
    await settle();
    return viewModel;
  }

  test('proposes the only member still to pay and what they owe after the auction', () async {
    final viewModel = await loaded();

    expect(viewModel.state.selectedMember, 'm-sofia');
    expect(viewModel.state.amountValue, 80);
    expect(viewModel.state.amountDiffers, isFalse);
    expect(viewModel.state.coveredBy, 'm-anna');
  });

  test('the amount owed is registered without a confirmed difference', () async {
    final viewModel = await loaded();

    final saved = await viewModel.registerCashContribution();

    expect(saved, isTrue);
    final call = repository.cashCalls.single;
    expect(call.membershipId, 'm-sofia');
    expect(call.amount, 80);
    expect(call.differenceConfirmed, isFalse);
  });

  test('a different amount is noticed, and travels with the confirmation of the organizer', () async {
    final viewModel = await loaded();

    viewModel.onAmountChanged('60,50');
    expect(viewModel.state.amountDiffers, isTrue);

    await viewModel.registerCashContribution(differenceConfirmed: true);

    final call = repository.cashCalls.single;
    expect(call.amount, 60.5);
    expect(call.differenceConfirmed, isTrue);
  });

  test('a different amount the service refuses keeps the form and says why', () async {
    repository.cashError = ruleBroken(
      'AMOUNT_MISMATCH',
      'El monto en efectivo es distinto del aporte; confirma la diferencia para registrarlo.',
    );
    final viewModel = await loaded();
    viewModel.onAmountChanged('60');

    final saved = await viewModel.registerCashContribution();

    expect(saved, isFalse);
    expect(
      viewModel.state.errorMessage,
      'El monto en efectivo es distinto del aporte; confirma la diferencia para registrarlo.',
    );
    expect(viewModel.state.amount, '60');
  });

  test('cash without an amount is not sent', () async {
    final viewModel = await loaded();
    viewModel.onAmountChanged('0');

    final saved = await viewModel.registerCashContribution();

    expect(saved, isFalse);
    expect(repository.cashCalls, isEmpty);
    expect(viewModel.state.errorMessage, 'Ingresa el monto recibido.');
  });

  test('the member who covers cannot be the member covered', () async {
    final viewModel = await loaded();

    viewModel.onMemberSelected('m-anna');
    final saved = await viewModel.registerCoverageContribution();

    expect(viewModel.state.coveredBy, isNull);
    expect(saved, isFalse);
    expect(viewModel.state.errorMessage, 'Elige quién lo cubre.');
    expect(repository.coverageCalls, isEmpty);
  });

  test('a coverage is registered with who covers it', () async {
    final viewModel = await loaded();

    viewModel.onCoveredBySelected('m-luis');
    final saved = await viewModel.registerCoverageContribution();

    expect(saved, isTrue);
    expect(repository.coverageCalls.single, (membershipId: 'm-sofia', coveredBy: 'm-luis'));
  });
}
