import 'package:dio/dio.dart';
import '../core/network/api_client.dart';
import '../core/network/api_endpoints.dart';
import '../models/order.dart';

class OrderService {
  final _api = ApiClient();

  Future<List<Order>> list({String? status}) async {
    final data = await _api.get(
      Endpoints.orders,
      queryParameters: {'status': ?status},
    );
    return (data['data'] as List?)
            ?.map((e) => Order.fromJson(e as Map<String, dynamic>))
            .toList() ??
        [];
  }

  Future<Order> show(String code) async {
    final data = await _api.get(Endpoints.order(code));
    return Order.fromJson(data['order'] as Map<String, dynamic>? ?? data);
  }

  Future<Map<String, dynamic>> paymentDetails() async {
    final data = await _api.get(Endpoints.platformConfig);
    return data['auction_payment_details'] as Map<String, dynamic>? ?? {};
  }

  Future<void> submitPayment(
    String code, {
    required String transactionId,
    required String proofPath,
  }) async {
    await _api.uploadFile(
      Endpoints.orderPay(code),
      data: FormData.fromMap({
        'transaction_id': transactionId,
        'proof': await MultipartFile.fromFile(proofPath),
      }),
    );
  }

  Future<void> schedulePickup(
    String code, {
    required String windowStart,
    required String windowEnd,
    String? warehouse,
    String? note,
  }) async {
    await _api.post(
      Endpoints.orderPickup(code),
      data: {
        'window_start': windowStart,
        'window_end': windowEnd,
        'warehouse': ?warehouse,
        'note': ?note,
      },
    );
  }
}
