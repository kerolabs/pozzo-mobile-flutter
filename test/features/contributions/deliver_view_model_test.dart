import 'package:flutter_test/flutter_test.dart';
import 'package:pozzo/features/contributions/application/contribution_use_cases.dart';
import 'package:pozzo/features/contributions/domain/contributions.dart';
import 'package:pozzo/features/contributions/presentation/organizer/organizer_view_models.dart';

import 'support/contribution_fakes.dart';

/// Delivering the pot, and what the organizer sees when the answer is lost: the app checks whether the
/// delivery was recorded before saying that it failed.
void main() {
  late FakeContributionRepository repository;
  late Period complete;

  setUp(() {
    complete = samplePeriod(
      state: PeriodState.potComplete,
      payoutAmount: 280,
      members: [
        member('m-anna', 'Anna Weber', state: ContributionState.validated, isMe: true, collects: true),
        member('m-sofia', 'Sofia Gonzales', state: ContributionState.validated),
        member('m-luis', 'Luis Rojas', state: ContributionState.covered),
      ],
    );
    repository = FakeContributionRepository(currentPeriod: complete);
  });

  Future<DeliverViewModel> loaded() async {
    final viewModel = DeliverViewModel(
      getPotState: GetPotStateUseCase(repository: repository),
      deliverPot: DeliverPotUseCase(repository: repository),
      getCycleHistory: GetCycleHistoryUseCase(repository: repository),
      groupId: groupId,
    );
    addTearDown(viewModel.dispose);
    await settle();
    return viewModel;
  }

  Period delivered() => samplePeriod(state: PeriodState.delivered, payoutAmount: 280);

  test('loads the complete pot of the period to deliver', () async {
    final viewModel = await loaded();

    expect(viewModel.state.isLoading, isFalse);
    expect(viewModel.state.period?.state, PeriodState.potComplete);
  });

  test('delivers the pot and opens the next turn', () async {
    const delivery = PotDelivery(
      deliveredPeriodId: periodId,
      deliveredTurn: 1,
      deliveredAmount: 280,
      cycleClosed: false,
      nextTurn: 2,
    );
    repository.deliverAnswers.add(delivery);
    final viewModel = await loaded();

    await viewModel.deliver();

    expect(viewModel.state.delivery, same(delivery));
    expect(viewModel.state.errorMessage, isNull);
    expect(viewModel.state.isSaving, isFalse);
  });

  test('a lost answer after a recorded delivery shows the delivery, not an error', () async {
    repository.deliverAnswers.add(noConnection());
    final viewModel = await loaded();
    repository
      ..cycle = sampleCycle(currentTurn: 2)
      ..periods = [delivered()];

    await viewModel.deliver();

    final shown = viewModel.state.delivery!;
    expect(shown.deliveredPeriodId, periodId);
    expect(shown.deliveredAmount, 280);
    expect(shown.cycleClosed, isFalse);
    expect(shown.nextTurn, 2);
    expect(viewModel.state.errorMessage, isNull);
  });

  test('a recorded delivery of the last turn shows the cycle closed', () async {
    repository.deliverAnswers.add(noConnection());
    final viewModel = await loaded();
    repository
      ..cycle = sampleCycle(isActive: false, currentTurn: 3)
      ..periods = [delivered()];

    await viewModel.deliver();

    expect(viewModel.state.delivery!.cycleClosed, isTrue);
    expect(viewModel.state.delivery!.nextTurn, isNull);
  });

  test('a delivery that was not recorded says the pot is still pending, and can be tried again', () async {
    repository.deliverAnswers
      ..add(noConnection())
      ..add(
        const PotDelivery(
          deliveredPeriodId: periodId,
          deliveredTurn: 1,
          deliveredAmount: 280,
          cycleClosed: false,
          nextTurn: 2,
        ),
      );
    final viewModel = await loaded();

    await viewModel.deliver();

    expect(viewModel.state.delivery, isNull);
    expect(viewModel.state.errorMessage, startsWith('No se registró la entrega'));
    expect(viewModel.state.errorMessage, endsWith('El pozo sigue pendiente de entrega; puedes intentarlo de nuevo.'));
    expect(viewModel.state.isSaving, isFalse);

    await viewModel.deliver();

    expect(repository.deliverCalls, 2);
    expect(viewModel.state.delivery!.nextTurn, 2);
    expect(viewModel.state.errorMessage, isNull);
  });

  test('a delivery that fails while the history cannot be read is reported as not recorded', () async {
    repository.deliverAnswers.add(ruleBroken('POT_NOT_COMPLETE', 'El pozo todavía no está completo.'));
    final viewModel = await loaded();
    repository.loadError = noConnection();

    await viewModel.deliver();

    expect(viewModel.state.delivery, isNull);
    expect(viewModel.state.errorMessage, contains('El pozo todavía no está completo.'));
  });
}
