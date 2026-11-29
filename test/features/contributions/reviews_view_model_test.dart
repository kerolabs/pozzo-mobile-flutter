import 'package:flutter_test/flutter_test.dart';
import 'package:pozzo/features/contributions/application/contribution_use_cases.dart';
import 'package:pozzo/features/contributions/domain/contributions.dart';
import 'package:pozzo/features/contributions/presentation/organizer/reviews_pages.dart';
import 'package:pozzo/features/savings_groups/application/group_use_cases.dart';

import 'support/contribution_fakes.dart';

/// C7: the organizer reviews a receipt that did not match, and can take a decision back while the pot
/// of the period is not delivered.
void main() {
  late FakeContributionRepository repository;
  final inconsistent = sampleContribution(
    id: 'c-1',
    status: ContributionStatus.inconsistent,
    inconsistencies: const [Inconsistency(field: 'PAYEE', expected: 'Anna Weber', found: 'Beltran Ramos')],
  );
  final approved = sampleContribution(id: 'c-2', status: ContributionStatus.approved);

  setUp(() {
    repository = FakeContributionRepository()
      ..pendingReviews = [inconsistent]
      ..reviewed = [approved];
  });

  Future<ReviewsViewModel> loaded() async {
    final viewModel = ReviewsViewModel(
      getPotState: GetPotStateUseCase(repository: repository),
      getPendingReviews: GetPendingReviewsUseCase(repository: repository),
      reviewContribution: ReviewContributionUseCase(repository: repository),
      getReviewed: GetReviewedContributionsUseCase(repository: repository),
      reopenReview: ReopenReviewUseCase(repository: repository),
      getMemberPhotos: GetMemberPhotosUseCase(repository: FakeSavingsGroupRepository()),
      groupId: groupId,
    );
    addTearDown(viewModel.dispose);
    await settle();
    return viewModel;
  }

  test('lists what waits for review and what can still be reviewed again', () async {
    final viewModel = await loaded();

    expect(viewModel.state.reviews, [inconsistent]);
    expect(viewModel.state.reviewed, [approved]);
    expect(viewModel.state.isLoading, isFalse);
  });

  test('the list of reviews still opens when the reviewed ones cannot be read', () async {
    repository.reviewedError = noConnection();

    final viewModel = await loaded();

    expect(viewModel.state.reviews, [inconsistent]);
    expect(viewModel.state.reviewed, isEmpty);
    expect(viewModel.state.errorMessage, isNull);
  });

  test('approves with the note trimmed', () async {
    final viewModel = await loaded();

    final saved = await viewModel.decide('c-1', ReviewDecision.approve, '  pagó el resto en efectivo  ');

    expect(saved, isTrue);
    expect(repository.reviews.single, (
      contributionId: 'c-1',
      decision: ReviewDecision.approve,
      note: 'pagó el resto en efectivo',
    ));
  });

  test('rejects without a note when the note is blank', () async {
    final viewModel = await loaded();

    await viewModel.decide('c-1', ReviewDecision.reject, '   ');

    expect(repository.reviews.single.note, isNull);
  });

  test('a decision the service refuses is not shown as taken', () async {
    repository.reviewError = ruleBroken('POT_ALREADY_DELIVERED', 'El pozo de este período ya se entregó.');
    final viewModel = await loaded();

    final saved = await viewModel.decide('c-1', ReviewDecision.approve, '');

    expect(saved, isFalse);
    expect(viewModel.state.errorMessage, 'El pozo de este período ya se entregó.');
    expect(viewModel.state.isSaving, isFalse);
  });

  test('reviewing again sends the contribution back to the list to review', () async {
    final viewModel = await loaded();
    repository
      ..pendingReviews = [inconsistent, sampleContribution(id: 'c-2', status: ContributionStatus.inconsistent)]
      ..reviewed = const [];

    await viewModel.reopen('c-2');

    expect(repository.reopened, ['c-2']);
    expect(viewModel.state.reviews.map((item) => item.id), ['c-1', 'c-2']);
    expect(viewModel.state.reviewed, isEmpty);
    expect(viewModel.state.reopening, isNull);
  });

  test('a review that cannot be taken back says why and keeps the lists', () async {
    repository.reopenError = ruleBroken('POT_ALREADY_DELIVERED', 'El pozo de este período ya se entregó.');
    final viewModel = await loaded();

    await viewModel.reopen('c-2');

    expect(viewModel.state.errorMessage, 'El pozo de este período ya se entregó.');
    expect(viewModel.state.reviewed, [approved]);
    expect(viewModel.state.reopening, isNull);
  });
}
