import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pozzo/core/network/api_exception.dart';
import 'package:pozzo/features/contributions/application/contribution_use_cases.dart';
import 'package:pozzo/features/contributions/domain/contributions.dart';
import 'package:pozzo/features/contributions/presentation/periods/past_periods_page.dart';
import 'package:pozzo/features/savings_groups/application/group_use_cases.dart';

import 'support/contribution_fakes.dart';

/// C6 and C13: the periods already delivered, and the image of the transfer with which the pot was paid.
void main() {
  late FakeContributionRepository repository;

  setUp(() => repository = FakeContributionRepository());

  Future<PastPeriodsViewModel> loaded() async {
    final viewModel = PastPeriodsViewModel(
      getCycleHistory: GetCycleHistoryUseCase(repository: repository),
      getMemberPhotos: GetMemberPhotosUseCase(repository: FakeSavingsGroupRepository()),
      groupId: groupId,
    );
    addTearDown(viewModel.dispose);
    await settle();
    return viewModel;
  }

  group('PastPeriodsViewModel', () {
    test('lists only the periods already delivered, newest first', () async {
      repository.periods = [
        samplePeriod(id: 'p-1', turnNumber: 1, state: PeriodState.delivered),
        samplePeriod(id: 'p-2', turnNumber: 2, state: PeriodState.delivered),
        samplePeriod(id: 'p-3', turnNumber: 3),
      ];

      final viewModel = await loaded();

      expect(viewModel.state.periods.map((period) => period.id), ['p-2', 'p-1']);
      expect(viewModel.state.isLoading, isFalse);
    });

    test('a cycle without deliveries shows an empty list', () async {
      repository.periods = [samplePeriod(turnNumber: 1)];

      final viewModel = await loaded();

      expect(viewModel.state.periods, isEmpty);
      expect(viewModel.state.errorMessage, isNull);
    });

    test('a history that cannot be read says why', () async {
      repository.loadError = noConnection();

      final viewModel = await loaded();

      expect(viewModel.state.errorMessage, 'No pudimos conectarnos. Revisa tu conexión e inténtalo de nuevo.');
      expect(viewModel.state.isLoading, isFalse);
    });
  });

  group('AttachPayoutProofUseCase', () {
    test('keeps the image of the transfer of the pot', () async {
      final image = Uint8List.fromList([7, 8, 9]);

      await AttachPayoutProofUseCase(repository: repository).execute(periodId, image);

      expect(repository.payoutProofs.single, image);
    });

    test('an empty image is refused before reaching the service', () {
      expect(
        () => AttachPayoutProofUseCase(repository: repository).execute(periodId, Uint8List(0)),
        throwsA(
          isA<AppException>().having(
            (error) => error.message,
            'message',
            'No pudimos leer esa imagen. Prueba con otra.',
          ),
        ),
      );
      expect(repository.payoutProofs, isEmpty);
    });
  });
}
