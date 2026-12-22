import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/auction.dart';
import '../../providers/seller_provider.dart';
import '../../services/auction_service.dart';

class AuctionPauseControls extends ConsumerStatefulWidget {
  const AuctionPauseControls({super.key, required this.auction});
  final Auction auction;

  @override
  ConsumerState<AuctionPauseControls> createState() => _AuctionPauseControlsState();
}

class _AuctionPauseControlsState extends ConsumerState<AuctionPauseControls> {
  bool busy = false;

  Future<void> act() async {
    var reason = '';
    var message = '';
    DateTime? resumeAt;
    final paused = widget.auction.status == AuctionStatus.paused;
    final confirmed = await showDialog<bool>(context: context, builder: (context) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: Text(paused ? 'Resume auction?' : 'Pause auction'),
        content: SingleChildScrollView(child: paused
          ? const Text('Bidding will resume with the remaining time.')
          : Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(onChanged: (value) => reason = value, maxLength: 500, decoration: const InputDecoration(labelText: 'Reason for audit')),
            TextField(onChanged: (value) => message = value, maxLength: 1000, decoration: const InputDecoration(labelText: 'Message to bidders')),
            TextButton(onPressed: () async {
              final now = DateTime.now();
              final date = await showDatePicker(context: context, firstDate: now, lastDate: DateTime(2100), initialDate: resumeAt ?? now.add(const Duration(days: 1)));
              if (date == null || !context.mounted) return;
              final time = await showTimePicker(context: context, initialTime: const TimeOfDay(hour: 10, minute: 0));
              if (time == null || !context.mounted) return;
              setDialogState(() => resumeAt = DateTime(date.year, date.month, date.day, time.hour, time.minute));
            }, child: Text(resumeAt == null ? 'Schedule resume (optional)' : 'Resume: ${resumeAt!.toLocal()}')),
            if (resumeAt != null) TextButton(onPressed: () => setDialogState(() => resumeAt = null), child: const Text('Remove schedule')),
          ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () {
            if (!paused && (reason.trim().isEmpty || message.trim().isEmpty || (resumeAt != null && !resumeAt!.isAfter(DateTime.now())))) return;
            Navigator.pop(context, true);
          }, child: const Text('Confirm')),
        ],
      ),
    ));
    final reasonText = reason.trim();
    final messageText = message.trim();
    if (!mounted || confirmed != true) return;
    setState(() => busy = true);
    try {
      if (paused) {
        await AuctionService().resume(widget.auction.code);
      } else {
        await AuctionService().pause(widget.auction.code, reasonText, messageText, resumeAt);
      }
      ref.invalidate(sellerAuctionsProvider);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$error')));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    if (widget.auction.status == AuctionStatus.paused && widget.auction.pauseMessage != null)
      Text('${widget.auction.pauseMessage}${widget.auction.resumeAt == null ? '' : ' · Resumes ${widget.auction.resumeAt!.toLocal()}'}'),
    TextButton(onPressed: busy ? null : act, child: Text(widget.auction.status == AuctionStatus.paused ? 'Resume auction' : 'Pause auction')),
  ]);
}
