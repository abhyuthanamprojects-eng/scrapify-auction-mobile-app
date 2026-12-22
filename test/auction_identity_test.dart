import 'package:flutter_test/flutter_test.dart';
import 'package:scrapify_auction/models/bid.dart';

void main() {
  test('identifies the current buyer and preserves the other buyer name', () {
    final own = Bid.fromJson({
      'id': 1,
      'is_mine': true,
      'bidder_display_name': 'Buyer A',
      'amount_inr': 100,
    });
    final other = Bid.fromJson({
      'id': 2,
      'is_mine': false,
      'bidder_display_name': 'Buyer B',
      'amount_inr': 105,
    });
    expect(own.vendorName, 'You');
    expect(other.vendorName, 'Buyer B');
  });

  test('uses a neutral name when the API omits the display name', () {
    expect(Bid.fromJson({'id': 3}).vendorName, 'Participant');
  });
}
