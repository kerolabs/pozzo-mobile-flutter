import 'package:flutter_test/flutter_test.dart';
import 'package:pozzo/features/contributions/application/contribution_use_cases.dart';
import 'package:pozzo/features/contributions/domain/auctions.dart';
import 'package:pozzo/features/contributions/presentation/auction/auction_view_model.dart';
import 'package:pozzo/features/savings_groups/application/group_use_cases.dart';
import 'package:pozzo/features/savings_groups/domain/savings_group.dart';

import 'support/contribution_fakes.dart';

/// C10: members who have not collected bid a discount on the pot, and the organizer closes the auction.
void main() {
  late FakeContributionRepository contributions;
  late FakeAuctionRepository auctions;
  late FakeSavingsGroupRepository groups;

  Turn turn(int number, String id, String name) =>
      Turn(turnNumber: number, membershipId: id, displayName: name, cutoffDate: cutoff, isMe: id == 'm-anna');

  setUp(() {
    contributions = FakeContributionRepository(cycle: sampleCycle(currentTurn: 2));
    auctions = FakeAuctionRepository();
    groups = FakeSavingsGroupRepository()
      ..turns = TurnCalendar(
        method: TurnMethod.auction,
        drawSeed: null,
        assignedAt: now,
        potAmount: 300,
        turns: [turn(1, 'm-anna', 'Anna Weber'), turn(2, 'm-sofia', 'Sofia Gonzales'), turn(3, 'm-luis', 'Luis Rojas')],
      );
  });

  Future<AuctionViewModel> loaded() async {
    final viewModel = AuctionViewModel(
      getTurnAuction: GetTurnAuctionUseCase(contributions: contributions, auctions: auctions),
      placeBid: PlaceBidUseCase(auctions: auctions),
      closeAuction: CloseAuctionUseCase(auctions: auctions),
      getTurns: GetTurnsUseCase(repository: groups),
      getMemberPhotos: GetMemberPhotosUseCase(repository: groups),
      groupId: groupId,
    );
    addTearDown(viewModel.dispose);
    await settle();
    return viewModel;
  }

  test('shows the auction of the current period and who can still win it', () async {
    final viewModel = await loaded();

    expect(viewModel.state.auction?.periodId, periodId);
    expect(viewModel.state.candidates.map((turn) => turn.membershipId), ['m-sofia', 'm-luis']);
  });

  test('a bid written with a comma is sent as an amount and tells when it is the highest', () async {
    auctions.bidAnswer = sampleAuction(myBid: 12.5, myBidIsHighest: true);
    final viewModel = await loaded();

    viewModel.onBidChanged('12,50');
    final message = await viewModel.bid();

    expect(auctions.bids.single, 12.5);
    expect(message, 'Tu oferta es la mayor por ahora.');
    expect(viewModel.state.bid, isEmpty);
    expect(viewModel.state.auction?.myBid, 12.5);
  });

  test('a bid that is not the highest is still recorded', () async {
    auctions.bidAnswer = sampleAuction(myBid: 15);
    final viewModel = await loaded();

    viewModel.onBidChanged('15');

    expect(await viewModel.bid(), 'Registramos tu oferta.');
  });

  test('a bid below the minimum shows the reason and keeps what was written', () async {
    auctions.bidError = ruleBroken('BID_BELOW_MINIMUM', 'La oferta mínima es S/ 10.');
    final viewModel = await loaded();

    viewModel.onBidChanged('5');
    final message = await viewModel.bid();

    expect(message, isNull);
    expect(viewModel.state.errorMessage, 'La oferta mínima es S/ 10.');
    expect(viewModel.state.bid, '5');
  });

  test('an empty bid is not sent and letters are dropped', () async {
    final viewModel = await loaded();

    viewModel.onBidChanged('abc');
    await viewModel.bid();

    expect(viewModel.state.bid, isEmpty);
    expect(auctions.bids, isEmpty);
  });

  test('closing hands back the auction with its winner', () async {
    final viewModel = await loaded();

    final closed = await viewModel.close(null);

    expect(closed, isTrue);
    expect(auctions.closes, [null]);
    expect(viewModel.state.auction?.status, AuctionStatus.closed);
    expect(viewModel.state.auction?.winnerMembershipId, 'm-sofia');
  });

  test("when nobody bid the organizer's choice is sent", () async {
    final viewModel = await loaded();

    await viewModel.close('m-luis');

    expect(auctions.closes, ['m-luis']);
    expect(viewModel.state.auction?.winnerMembershipId, 'm-luis');
  });

  test('a close that fails leaves the auction open and says why', () async {
    auctions.closeError = noConnection();
    final viewModel = await loaded();

    final closed = await viewModel.close(null);

    expect(closed, isFalse);
    expect(viewModel.state.auction?.isOpen, isTrue);
    expect(viewModel.state.errorMessage, 'No pudimos conectarnos. Revisa tu conexión e inténtalo de nuevo.');
    expect(viewModel.state.isClosing, isFalse);
  });
}
