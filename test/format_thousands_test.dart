import 'package:flutter_test/flutter_test.dart';

import 'package:recalldeck/main.dart';

void main() {
  test('formats 684 as 684', () {
    expect(formatThousands(684), '684');
  });

  test('formats 1800 as 1,800', () {
    expect(formatThousands(1800), '1,800');
  });

  test('formats 1234567 as 1,234,567', () {
    expect(formatThousands(1234567), '1,234,567');
  });
}
