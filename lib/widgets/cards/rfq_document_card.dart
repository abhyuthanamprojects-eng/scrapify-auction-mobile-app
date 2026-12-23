import 'dart:convert';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/auction.dart';
import '../../providers/auction_provider.dart';
import '../../services/auction_service.dart';

class RfqDocumentCard extends ConsumerStatefulWidget {
  final Auction auction;
  const RfqDocumentCard({super.key, required this.auction});

  @override
  ConsumerState<RfqDocumentCard> createState() => _RfqDocumentCardState();
}

class _RfqDocumentCardState extends ConsumerState<RfqDocumentCard> {
  final service = AuctionService();
  PlatformFile? file;
  bool busy = false;
  String? message;
  String? reason;

  @override
  void initState() {
    super.initState();
    loadReason();
  }

  Future<void> loadReason() async {
    try {
      final rows = await service.getRfqSubmissions(widget.auction.code);
      if (mounted) setState(() => reason = rows.isEmpty ? null : rows.first['review_reason'] as String?);
    } catch (_) {
      // The auction detail still provides the current status.
    }
  }

  Future<void> pick() async {
    try {
      final result = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['pdf'], withData: true);
      if (!mounted || result == null) return;
      final selected = result.files.single;
      setState(() {
        if (selected.bytes == null || selected.size > 10 * 1024 * 1024) {
          file = null;
          message = 'Select a PDF of up to 10 MB.';
        } else {
          file = selected;
          message = null;
        }
      });
    } catch (e) {
      if (mounted) setState(() => message = e.toString());
    }
  }

  Future<void> template() async {
    final a = widget.auction;
    final content = 'SCRAPIFY AUCTIONS RFQ TEMPLATE\nTEMPLATE_VERSION: 1\nAUCTION_CODE: ${a.code}\nAUCTION_TITLE: ${a.title}\nPARTICIPANT_REFERENCE: \nPARTICIPANT_NAME: \nQUANTITY: ${a.quantity ?? ""}\nUNIT: ${a.uom ?? ""}\nUNIT_PRICE: \nTOTAL_QUOTATION_VALUE: \nTAXES: \nGRAND_TOTAL: \nQUOTATION_REFERENCE: \nQUOTATION_DATE: \nVALIDITY: \nAUTHORIZED_SIGNATORY: \n';
    try {
      await FilePicker.platform.saveFile(fileName: 'rfq-template-${a.code}.txt', bytes: Uint8List.fromList(utf8.encode(content)));
    } catch (e) {
      if (mounted) setState(() => message = e.toString());
    }
  }

  Future<void> submit() async {
    final selected = file;
    if (selected?.bytes == null) return;
    setState(() { busy = true; message = null; });
    try {
      await service.submitRfqDocument(widget.auction.code, selected!.bytes!, selected.name);
      if (!mounted) return;
      setState(() { file = null; message = 'RFQ submitted for admin review.'; });
      ref.invalidate(auctionDetailProvider(widget.auction.code));
      await loadReason();
    } catch (e) {
      if (mounted) setState(() => message = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void didUpdateWidget(covariant RfqDocumentCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.auction.myRfqStatus != widget.auction.myRfqStatus) loadReason();
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.auction;
    final canSubmit = a.isRegistered && a.termsAccepted && a.registrationOpen &&
      (a.myRfqStatus == null || ['rejected', 'resubmission_required'].contains(a.myRfqStatus));
    return Card(
      margin: const EdgeInsets.all(16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('RFQ qualification', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          const Text('Complete the template and upload your quotation as a PDF. Admin approval is required before bidding.'),
          const SizedBox(height: 8),
          Text('Status: ${(a.myRfqStatus ?? "Not submitted").replaceAll("_", " ")}'),
          if (reason != null) Text('Review reason: $reason'),
          if (!a.isRegistered || !a.termsAccepted) const Text('Register and accept the auction terms first.'),
          if (canSubmit) ...[
            TextButton(onPressed: template, child: const Text('Save template')),
            OutlinedButton(onPressed: busy ? null : pick, child: Text(file?.name ?? 'Select quotation PDF')),
            ElevatedButton(onPressed: file == null || busy ? null : submit, child: Text(busy ? 'Submitting…' : 'Submit RFQ')),
          ],
          if (message != null) Text(message!),
        ]),
      ),
    );
  }
}
