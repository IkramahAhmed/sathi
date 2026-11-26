import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart' show Routes;

/// True while a request to put the cursor in the Today quick-add box is waiting.
class QuickAddFocus extends Notifier<bool> {
  @override
  bool build() => false;

  void request() => state = true;
  void clear() => state = false;
}

final quickAddFocusProvider = NotifierProvider<QuickAddFocus, bool>(
  QuickAddFocus.new,
);

/// Where the home-screen "Add expense" button lands. It asks the Today screen to
/// focus its quick-add box, then shows Today.
class QuickAddEntry extends ConsumerStatefulWidget {
  const QuickAddEntry({super.key});

  @override
  ConsumerState<QuickAddEntry> createState() => _QuickAddEntryState();
}

class _QuickAddEntryState extends ConsumerState<QuickAddEntry> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(quickAddFocusProvider.notifier).request();
      context.go(Routes.home);
    });
  }

  @override
  Widget build(BuildContext context) => const Scaffold();
}
