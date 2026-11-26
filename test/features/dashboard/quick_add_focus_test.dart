import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saathi/features/dashboard/presentation/quick_add_focus.dart';

void main() {
  test('a request for the quick-add box waits until it is cleared', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    expect(container.read(quickAddFocusProvider), isFalse);
    container.read(quickAddFocusProvider.notifier).request();
    expect(container.read(quickAddFocusProvider), isTrue);
    container.read(quickAddFocusProvider.notifier).clear();
    expect(container.read(quickAddFocusProvider), isFalse);
  });
}
