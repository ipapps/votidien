import 'package:flutter_test/flutter_test.dart';

/// Each of [others] differs from [base] in one field only, so none is equal.
void expectEachFieldCounts(Object base, List<Object> others) {
  for (final (index, other) in others.indexed) {
    expect(other, isNot(base), reason: 'variant $index');
  }
}
