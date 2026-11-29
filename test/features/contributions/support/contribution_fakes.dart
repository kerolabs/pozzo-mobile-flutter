import 'dart:collection';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pozzo/core/network/api_exception.dart';
import 'package:pozzo/features/contributions/domain/auctions.dart';
import 'package:pozzo/features/contributions/domain/contributions.dart';
import 'package:pozzo/features/savings_groups/domain/savings_group.dart';
import 'package:pozzo/features/savings_groups/domain/savings_group_repository.dart';

const groupId = 'group-1';
const cycleId = 'cycle-1';
const periodId = 'period-1';
final cutoff = DateTime(2026, 11, 30);
final now = DateTime.utc(2026, 11, 20, 15);

/// Lets the view model finish the requests it started, such as the load its constructor launches.
Future<void> settle() async {
  for (var i = 0; i < 10; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

/// The failure the backend sends for a business rule, as the app reads it.
ApiException ruleBroken(String code, String message) => ApiException(status: 422, code: code, message: message);

/// The failure the app reports when it cannot reach the backend.
ApiException noConnection() => const ApiException(
  status: 0,
  code: 'NETWORK_ERROR',
  message: 'No pudimos conectarnos. Revisa tu conexión e inténtalo de nuevo.',
);

Cycle sampleCycle({bool isActive = true, int currentTurn = 1}) => Cycle(
  id: cycleId,
  groupId: groupId,
  groupName: 'Junta Los Olivos',
  isActive: isActive,
  currentTurn: currentTurn,
  totalTurns: 3,
  contributionAmount: 100,
  potAmount: 300,
  destinationMethod: 'YAPE',
  destinationPhone: '999000123',
  payeeName: 'Anna Weber',
  isOrganizer: true,
  myMembershipId: 'm-anna',
  myTurnNumber: 1,
);

MemberContribution member(
  String id,
  String name, {
  ContributionState state = ContributionState.pending,
  double? amount,
  bool isMe = false,
  bool collects = false,
}) => MemberContribution(
  membershipId: id,
  displayName: name,
  isMe: isMe,
  collects: collects,
  state: state,
  contributionId: null,
  amount: amount,
);

Period samplePeriod({
  String id = periodId,
  int turnNumber = 1,
  PeriodState state = PeriodState.open,
  List<MemberContribution>? members,
  double payoutAmount = 300,
}) {
  final list =
      members ??
      [
        member('m-anna', 'Anna Weber', isMe: true, collects: true),
        member('m-sofia', 'Sofia Gonzales'),
        member('m-luis', 'Luis Rojas'),
      ];
  return Period(
    id: id,
    cycleId: cycleId,
    groupName: 'Junta Los Olivos',
    turnNumber: turnNumber,
    totalTurns: 3,
    state: state,
    cutoffDate: cutoff,
    daysToCutoff: 10,
    payoutMembershipId: 'm-anna',
    payoutMemberName: 'Anna Weber',
    contributionAmount: 100,
    potAmount: 300,
    collectedAmount: 0,
    missingAmount: 300,
    settledCount: 0,
    membersCount: list.length,
    myState: list.where((item) => item.isMe).firstOrNull?.state,
    members: list,
    payoutAmount: payoutAmount,
  );
}

Contribution sampleContribution({
  String id = 'c-1',
  String membershipId = 'm-sofia',
  double amount = 100,
  ContributionMethod method = ContributionMethod.transfer,
  ContributionStatus status = ContributionStatus.validated,
  List<Inconsistency> inconsistencies = const [],
}) => Contribution(
  id: id,
  periodId: periodId,
  membershipId: membershipId,
  memberName: 'Sofia Gonzales',
  amount: amount,
  method: method,
  status: status,
  receipt: null,
  inconsistencies: inconsistencies,
  registeredAt: now,
);

Auction sampleAuction({
  double? myBid,
  bool myBidIsHighest = false,
  AuctionStatus status = AuctionStatus.open,
  String? winner,
}) => Auction(
  periodId: periodId,
  turnNumber: 1,
  status: status,
  closesOn: cutoff.subtract(const Duration(days: 3)),
  minimumBid: 10,
  potAmount: 300,
  fallback: AuctionFallback.draw,
  canBid: true,
  myBid: myBid,
  myBidIsHighest: myBidIsHighest,
  bids: const [],
  winnerMembershipId: winner,
  winnerName: winner == null ? null : 'Sofia Gonzales',
  discount: null,
  payoutAmount: null,
  resolution: null,
  closedAt: winner == null ? null : now,
);

/// A contribution repository in memory: the test sets each answer and reads what the view model sent.
class FakeContributionRepository extends Fake implements ContributionRepository {
  FakeContributionRepository({Cycle? cycle, Period? currentPeriod})
    : cycle = cycle ?? sampleCycle(),
      currentPeriod = currentPeriod ?? samplePeriod();

  Cycle cycle;
  Period currentPeriod;
  List<Period>? periods;
  Object? loadError;

  final registered = <ReceiptData>[];
  Object? registerError;

  final cashCalls = <({String membershipId, double amount, DateTime receivedOn, bool differenceConfirmed})>[];
  Object? cashError;

  final coverageCalls = <({String membershipId, String coveredBy})>[];

  final attachedImages = <Uint8List>[];
  Object? attachError;

  List<Contribution> pendingReviews = const [];
  List<Contribution> reviewed = const [];
  Object? reviewedError;
  final reviews = <({String contributionId, ReviewDecision decision, String? note})>[];
  Object? reviewError;
  final reopened = <String>[];
  Object? reopenError;

  final deliverAnswers = Queue<Object>();
  int deliverCalls = 0;

  final payoutProofs = <Uint8List>[];

  @override
  Future<Cycle> getCycleOfGroup(String groupId) async {
    if (loadError != null) throw loadError!;
    return cycle;
  }

  @override
  Future<Period> getCurrentPeriod(String cycleId) async => currentPeriod;

  @override
  Future<List<Period>> getPeriods(String cycleId) async => periods ?? [currentPeriod];

  @override
  Future<Contribution> registerContribution(String periodId, ReceiptData receipt) async {
    registered.add(receipt);
    if (registerError != null) throw registerError!;
    return sampleContribution(membershipId: 'm-anna', amount: receipt.amount);
  }

  @override
  Future<Contribution> registerCash(
    String periodId,
    String membershipId,
    double amount,
    DateTime receivedOn, {
    bool differenceConfirmed = false,
  }) async {
    cashCalls.add((
      membershipId: membershipId,
      amount: amount,
      receivedOn: receivedOn,
      differenceConfirmed: differenceConfirmed,
    ));
    if (cashError != null) throw cashError!;
    return sampleContribution(membershipId: membershipId, amount: amount, method: ContributionMethod.cash);
  }

  @override
  Future<Contribution> registerCoverage(String periodId, String membershipId, String coveredByMembershipId) async {
    coverageCalls.add((membershipId: membershipId, coveredBy: coveredByMembershipId));
    return sampleContribution(membershipId: membershipId, method: ContributionMethod.coverage);
  }

  @override
  Future<Contribution> attachReceiptImage(String contributionId, Uint8List jpeg) async {
    attachedImages.add(jpeg);
    if (attachError != null) throw attachError!;
    return sampleContribution(id: contributionId);
  }

  @override
  Future<List<Contribution>> getPendingReviews(String periodId) async => pendingReviews;

  @override
  Future<List<Contribution>> getReviewed(String periodId) async {
    if (reviewedError != null) throw reviewedError!;
    return reviewed;
  }

  @override
  Future<Contribution> review(String contributionId, ReviewDecision decision, String? note) async {
    reviews.add((contributionId: contributionId, decision: decision, note: note));
    if (reviewError != null) throw reviewError!;
    return sampleContribution(id: contributionId, status: ContributionStatus.approved);
  }

  @override
  Future<Contribution> reopenReview(String contributionId) async {
    reopened.add(contributionId);
    if (reopenError != null) throw reopenError!;
    return sampleContribution(id: contributionId, status: ContributionStatus.inconsistent);
  }

  @override
  Future<PotDelivery> deliverPot(String periodId) async {
    deliverCalls++;
    final answer = deliverAnswers.removeFirst();
    if (answer is PotDelivery) return answer;
    throw answer;
  }

  @override
  Future<void> attachPayoutProof(String periodId, Uint8List jpeg) async => payoutProofs.add(jpeg);
}

class FakeAuctionRepository extends Fake implements AuctionRepository {
  Auction current = sampleAuction();

  final bids = <double>[];
  Auction? bidAnswer;
  Object? bidError;

  final closes = <String?>[];
  Object? closeError;

  @override
  Future<Auction> getAuction(String periodId) async => current;

  @override
  Future<Auction> placeBid(String periodId, double amount) async {
    bids.add(amount);
    if (bidError != null) throw bidError!;
    return bidAnswer ?? sampleAuction(myBid: amount);
  }

  @override
  Future<Auction> closeAuction(String periodId, String? winnerMembershipId) async {
    closes.add(winnerMembershipId);
    if (closeError != null) throw closeError!;
    return sampleAuction(status: AuctionStatus.closed, winner: winnerMembershipId ?? 'm-sofia');
  }
}

/// A receipt reader that gives what the test sets, or fails, instead of running ML Kit.
class FakeReceiptReader implements ReceiptReader {
  ReadReceipt? answer;
  Object? error;
  final paths = <String>[];

  @override
  Future<ReadReceipt?> read(String imagePath) async {
    paths.add(imagePath);
    if (error != null) throw error!;
    return answer;
  }
}

/// The savings group repository the contribution screens only read photos and turns from.
class FakeSavingsGroupRepository extends Fake implements SavingsGroupRepository {
  TurnCalendar? turns;

  @override
  Future<List<Member>> getMembers(String groupId) async => const [];

  @override
  Future<TurnCalendar> getTurns(String groupId) async => turns!;
}
