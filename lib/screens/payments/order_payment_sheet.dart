import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/utils/file_picker_service.dart';
import '../../core/utils/formatters.dart';
import '../../models/order.dart';
import '../../services/order_service.dart';

class OrderPaymentSheet extends StatefulWidget {
  const OrderPaymentSheet({
    super.key,
    required this.order,
    required this.service,
  });

  final Order order;
  final OrderService service;

  @override
  State<OrderPaymentSheet> createState() => _OrderPaymentSheetState();
}

class _OrderPaymentSheetState extends State<OrderPaymentSheet> {
  final _reference = TextEditingController();
  late Future<Map<String, dynamic>> _details;
  PickedAttachment? _proof;
  String? _error;
  bool _busy = false;
  bool _submitted = false;

  @override
  void initState() {
    super.initState();
    _details = widget.service.paymentDetails();
  }

  @override
  void dispose() {
    _reference.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final path = _proof?.path;
    if (path == null || _reference.text.trim().isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.service.submitPayment(
        widget.order.code,
        transactionId: _reference.text.trim(),
        proofPath: path,
      );
      if (mounted) setState(() => _submitted = true);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final order = widget.order;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          20,
          20,
          MediaQuery.viewInsetsOf(context).bottom + 20,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Order ${order.code}',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            if (order.paidAt != null)
              const Text('Payment verified by finance.')
            else if (_submitted || order.paymentStatus == 'pending')
              Text(
                'Reference ${_submitted ? _reference.text.trim() : order.paymentReference ?? ""} is awaiting finance review.',
              )
            else
              FutureBuilder<Map<String, dynamic>>(
                future: _details,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return TextButton(
                      onPressed: () => setState(
                        () => _details = widget.service.paymentDetails(),
                      ),
                      child: const Text(
                        'Could not load payment instructions. Retry',
                      ),
                    );
                  }
                  if (!snapshot.hasData) {
                    return const CircularProgressIndicator();
                  }
                  final data = snapshot.data!;
                  String field(String key) =>
                      data[key]?.toString().trim() ?? '';
                  final hasBank = [
                    'bank_name',
                    'account_name',
                    'account_number',
                    'ifsc',
                  ].every((key) => field(key).isNotEmpty);
                  final upi = field('upi_id');
                  final qr = field('qr_url');
                  if (!hasBank && upi.isEmpty && qr.isEmpty) {
                    return const Text(
                      'Payment instructions are currently unavailable.',
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Transfer ${Formatters.formatINR(order.balanceDueInr)} and upload your receipt.',
                      ),
                      if (order.paymentRejection != null)
                        Text('Proof rejected: ${order.paymentRejection}'),
                      if (hasBank)
                        SelectableText(
                          "${field('bank_name')} · ${field('account_name')}\nAccount ${field('account_number')} · IFSC ${field('ifsc')}",
                        ),
                      if (upi.isNotEmpty) SelectableText('UPI ID: $upi'),
                      if (qr.isNotEmpty)
                        Image.network(
                          qr,
                          width: 160,
                          semanticLabel: 'Auction payment QR code',
                          errorBuilder: (_, _, _) =>
                              const Text('QR image could not load.'),
                        ),
                      TextField(
                        controller: _reference,
                        enabled: !_busy,
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(120),
                        ],
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          labelText: 'UTR or transaction ID',
                        ),
                      ),
                      TextButton(
                        onPressed: _busy
                            ? null
                            : () async {
                                final proof = await AppFilePicker.pickDocument(
                                  allowedExtensions: [
                                    'pdf',
                                    'jpg',
                                    'jpeg',
                                    'png',
                                    'webp',
                                  ],
                                );
                                if (mounted && proof != null) {
                                  setState(() {
                                    _proof =
                                        proof.sizeInBytes <= 10 * 1024 * 1024
                                        ? proof
                                        : null;
                                    _error = _proof == null
                                        ? 'Choose a receipt up to 10 MB.'
                                        : null;
                                  });
                                }
                              },
                        child: Text(_proof?.name ?? 'Choose payment receipt'),
                      ),
                      if (_error != null) Text(_error!),
                      FilledButton(
                        onPressed:
                            _busy ||
                                _reference.text.trim().isEmpty ||
                                _proof?.path == null
                            ? null
                            : _submit,
                        child: Text(
                          _busy ? 'Uploading…' : 'Submit payment proof',
                        ),
                      ),
                    ],
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}
