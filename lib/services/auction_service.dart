import 'dart:io';
import 'package:dio/dio.dart';

import '../core/network/api_client.dart';
import '../core/network/api_endpoints.dart';
import '../models/auction.dart';
import '../models/bid.dart';
import '../models/lot.dart';

class AuctionService {
  final _api = ApiClient();

  Future<List<Map<String, dynamic>>> getRfqSubmissions(String code) async {
    final result = await _api.get('/auctions/$code/rfq-submissions');
    return (result['data'] as List? ?? const []).cast<Map<String, dynamic>>();
  }

  Future<void> submitRfqDocument(String code, List<int> bytes, String filename) async {
    await _api.uploadFile('/auctions/$code/rfq-submissions', data: FormData.fromMap({
      'file': MultipartFile.fromBytes(bytes, filename: filename),
      'template_version': '1',
    }));
  }

  Future<List<Auction>> myAuctions() async {
    final auctions = <String, Auction>{};
    var page = 1;
    var lastPage = 1;
    do {
      final response = await _api.get('/my-auctions', queryParameters: {
        'per_page': 100,
        'page': page,
      });
      for (final row in (response['data'] as List? ?? const [])) {
        final auction = Auction.fromJson(row as Map<String, dynamic>);
        auctions[auction.code] = auction;
      }
      final meta = response['meta'] as Map?;
      lastPage = (meta?['last_page'] as num?)?.toInt() ?? 1;
      page++;
    } while (page <= lastPage);
    return auctions.values.toList();
  }

  Future<({List<Auction> auctions, int total})> list({
    String? status,
    String? category,
    String? segment,
    String? search,
    String? direction,
    bool mine = false,
    bool invited = false,
    int perPage = 25,
    int page = 1,
  }) async {
    final data = await _api.get(
      Endpoints.auctions,
      queryParameters: {
        'status': ?status,
        'category': ?category,
        'segment': ?segment,
        'search': ?search,
        'direction': ?direction,
        if (mine) 'mine': true,
        if (invited) 'invited': true,
        'per_page': perPage,
        'page': page,
      },
    );

    final list =
        (data['data'] as List?)
            ?.map((e) => Auction.fromJson(e as Map<String, dynamic>))
            .toList() ??
        [];
    final total = (data['meta'] as Map?)?['total'] as int? ?? list.length;
    return (auctions: list, total: total);
  }

  Future<Auction> show(String code) async {
    final data = await _api.get(Endpoints.auction(code));
    final inner = data['data'] as Map<String, dynamic>? ?? data;
    return Auction.fromJson(inner);
  }

  Future<Map<String, dynamic>> liveState(String code) async {
    return await _api.get(Endpoints.auctionLiveState(code));
  }

  Future<Auction> create(Map<String, dynamic> body) async {
    final data = await _api.post(Endpoints.auctions, data: body);
    final inner = data['data'] as Map<String, dynamic>? ?? data;
    return Auction.fromJson(inner);
  }

  Future<Auction> update(String code, Map<String, dynamic> body) async {
    final data = await _api.patch(Endpoints.auction(code), data: body);
    final inner = data['data'] as Map<String, dynamic>? ?? data;
    return Auction.fromJson(inner);
  }

  Future<void> updateConfiguration(
    String code,
    Map<String, dynamic> body,
  ) async {
    final response = await _api.patch(Endpoints.auctionConfiguration(code), data: body);
    final data = response['data'];
    if (body['bidder_privacy'] == true &&
        (data is! Map || data['bidder_privacy'] != true)) {
      throw Exception('Bidder privacy could not be confirmed. The API must be updated before submission.');
    }
  }

  Future<void> submit(String code) async {
    await _api.post(Endpoints.auctionSubmit(code));
  }

  Future<void> pause(String code, String reason, String message, DateTime? resumeAt) async {
    await _api.post('/auctions/$code/pause', data: {
      'reason': reason, 'message': message,
      if (resumeAt != null) 'resume_at': resumeAt.toUtc().toIso8601String(),
    });
  }

  Future<void> resume(String code) async {
    await _api.post('/auctions/$code/resume');
  }

  Future<({bool interested, int count})> markInterested(
    String code, {
    String? anonKey,
  }) async {
    final data = await _api.post(
      Endpoints.auctionInterested(code),
      data: anonKey != null ? {'anon_key': anonKey} : null,
      anonymous: true,
    );
    return (
      interested: data['interested'] as bool? ?? true,
      count: data['interested_count'] as int? ?? 0,
    );
  }

  Future<({bool interested, int count})> unmarkInterested(
    String code, {
    String? anonKey,
  }) async {
    final data = await _api.delete(
      Endpoints.auctionInterested(code),
      queryParameters: anonKey != null ? {'anon_key': anonKey} : null,
    );
    return (
      interested: data['interested'] as bool? ?? false,
      count: data['interested_count'] as int? ?? 0,
    );
  }

  // Lots
  Future<List<Lot>> lots(String code) async {
    final data = await _api.get(Endpoints.auctionLots(code));
    return (data['data'] as List?)
            ?.map((e) => Lot.fromJson(e as Map<String, dynamic>))
            .toList() ??
        [];
  }

  Future<Lot> lotDetail(String code, String lotId) async {
    final data = await _api.get(Endpoints.auctionLot(code, lotId));
    final inner = data['data'] as Map<String, dynamic>? ?? data;
    return Lot.fromJson(inner);
  }

  Future<Lot> createLot(String code, Map<String, dynamic> body) async {
    final data = await _api.post(Endpoints.auctionLots(code), data: body);
    final inner = data['data'] as Map<String, dynamic>? ?? data;
    return Lot.fromJson(inner);
  }

  // Bids for an auction
  Future<List<Bid>> bids(String code, {String? lot, int perPage = 50}) async {
    final data = await _api.get(
      Endpoints.auctionBids(code),
      queryParameters: {'lot': ?lot, 'per_page': perPage},
    );
    return (data['data'] as List?)
            ?.map((e) => Bid.fromJson(e as Map<String, dynamic>))
            .toList() ??
        [];
  }

  // Pre-Auction Inspections & Gate Passes
  Future<Map<String, dynamic>> getInspections(String code) async {
    return await _api.get(Endpoints.auctionInspections(code));
  }

  Future<Map<String, dynamic>> bookInspection(
    String code,
    Map<String, dynamic> body,
  ) async {
    return await _api.post(Endpoints.auctionInspections(code), data: body);
  }

  Future<Map<String, dynamic>> verifyGatePass(String qrToken) async {
    return await _api.get(Endpoints.verifyGatePass(qrToken), anonymous: true);
  }

  Future<Map<String, dynamic>> scanGatePass(String qrToken) async {
    return await _api.post(Endpoints.scanGatePass(qrToken));
  }

  // RFx & Technical Qualification
  Future<Map<String, dynamic>> getRfx(String code) async {
    return await _api.get(Endpoints.auctionRfx(code));
  }

  Future<Map<String, dynamic>> submitRfx(
    String code,
    int packageId,
    Map<String, dynamic> answers,
  ) async {
    return await _api.post(
      Endpoints.submitRfx(code, packageId),
      data: {'answers': answers},
    );
  }

  // Clarifications & Addenda
  Future<Map<String, dynamic>> getClarifications(String code) async {
    return await _api.get(Endpoints.auctionClarifications(code));
  }

  Future<Map<String, dynamic>> askClarification(
    String code,
    String question, {
    String? section,
    bool isPublic = true,
  }) async {
    return await _api.post(
      Endpoints.auctionClarifications(code),
      data: {
        'question': question,
        'section': section ?? 'Commercial Terms',
        'is_public': isPublic,
      },
    );
  }

  Future<Map<String, dynamic>> acknowledgeAddendum(
    String code,
    int addendumId,
  ) async {
    return await _api.post(Endpoints.acknowledgeAddendum(code, addendumId));
  }

  // Awards & Fallback
  Future<Map<String, dynamic>> getAwards(String code) async {
    return await _api.get(Endpoints.auctionAwards(code));
  }

  Future<Map<String, dynamic>> acceptAward(int awardId) async {
    return await _api.post(Endpoints.acceptAward(awardId));
  }

  Future<Map<String, dynamic>> declineAward(int awardId, String reason) async {
    return await _api.post(
      Endpoints.acceptAward(awardId),
      data: {'status': 'declined', 'reason': reason},
    );
  }

  // Disputes & Arbitration
  Future<List<Map<String, dynamic>>> listDisputes() async {
    final rows = <Map<String, dynamic>>[];
    var page = 1;
    while (true) {
      final response = await _api.get(Endpoints.disputes, queryParameters: {'page': page, 'per_page': 100});
      rows.addAll((response['data'] as List? ?? []).map((row) => Map<String, dynamic>.from(row)));
      final lastPage = int.tryParse('${response['meta']?['last_page'] ?? 1}') ?? 1;
      if (page >= lastPage) break;
      page++;
    }
    return rows;
  }

  Future<Map<String, dynamic>> raiseDispute(Map<String, dynamic> body) async {
    return await _api.post(Endpoints.disputes, data: body);
  }

  Future<Map<String, dynamic>> addDisputeMessage(
    String code,
    String message,
  ) async {
    return await _api.post(
      Endpoints.disputeMessage(code),
      data: {'message': message},
    );
  }

  Future<Map<String, dynamic>> uploadDisputeEvidence(
    String code,
    Map<String, dynamic> body,
  ) async {
    return await _api.post(Endpoints.disputeEvidence(code), data: body);
  }

  // Auction Terms
  Future<void> acceptAuctionTerms(String code) async {
    await _api.post(Endpoints.acceptTerms(code));
  }

  // Auction Documents
  Future<Map<String, dynamic>> uploadAuctionDocument(
    String code,
    String docType,
    File file,
  ) async {
    final formData = FormData.fromMap({
      'doc_type': docType,
      'file': await MultipartFile.fromFile(
        file.path,
        filename: file.path.split('/').last,
      ),
    });
    return await _api.uploadFile(
      Endpoints.auctionDocumentUpload(code),
      data: formData,
    );
  }

  Future<List<Map<String, dynamic>>> getAuctionDocuments(String code) async {
    final data = await _api.get(Endpoints.auctionDocuments(code));
    return (data['documents'] as List?)
            ?.map((e) => e as Map<String, dynamic>)
            .toList() ??
        [];
  }

  Future<List<int>> downloadAuctionDocument(String code, int id) async {
    return await _api.downloadBytes(Endpoints.auctionDocumentDownload(code, id));
  }
}
