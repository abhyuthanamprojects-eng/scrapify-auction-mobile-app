import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scrapify_auction/models/auction.dart';
import 'package:scrapify_auction/screens/seller/auction_pause_controls.dart';

void main() {
  test('reads the frozen timing and scheduled pause from the server', () {
    final auction = Auction.fromJson({
      'code': 'AUC-TEST',
      'status': 'paused',
      'bid_extension_minutes': 5,
      'pause_message': 'Resumes tomorrow',
      'resume_at': '2026-12-22T10:00:00Z',
    });
    expect(auction.status, AuctionStatus.paused);
    expect(auction.bidExtensionMinutes, 5);
    expect(auction.pauseMessage, 'Resumes tomorrow');
    expect(auction.resumeAt, DateTime.parse('2026-12-22T10:00:00Z'));
  });

  testWidgets('seller can open and cancel pause controls', (tester) async {
    await tester.pumpWidget(ProviderScope(child: MaterialApp(home: Scaffold(
      body: AuctionPauseControls(auction: Auction(code: 'AUC-TEST', title: 'Test', company: 'Seller', status: AuctionStatus.live)),
    ))));
    await tester.tap(find.text('Pause auction'));
    await tester.pumpAndSettle();
    expect(find.text('Reason for audit'), findsOneWidget);
    expect(find.text('Message to bidders'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Pause auction'), findsOneWidget);
  });
}
