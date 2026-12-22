import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Refresh active lists while the app is visible. Providers dispose the timer
/// when their last listener leaves.
void refreshAuctionListPeriodically(Ref ref) {
  final observer = _ResumeRefresh(() => ref.invalidateSelf());
  WidgetsBinding.instance.addObserver(observer);
  final timer = Timer.periodic(const Duration(seconds: 30), (_) {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle == null || lifecycle == AppLifecycleState.resumed) {
      ref.invalidateSelf();
    }
  });
  ref.onDispose(() {
    timer.cancel();
    WidgetsBinding.instance.removeObserver(observer);
  });
}

class _ResumeRefresh extends WidgetsBindingObserver {
  final VoidCallback refresh;
  _ResumeRefresh(this.refresh);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) refresh();
  }
}
