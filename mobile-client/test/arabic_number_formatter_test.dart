import 'package:flutter_test/flutter_test.dart';
import 'package:mahd_app/core/utils/arabic_number_formatter.dart';

void main() {
  group('ArabicNumberFormatter.parsePositiveDouble (J-04 / J-05)', () {
    test('parses Arabic-Indic numerals and Arabic decimal separator', () {
      expect(ArabicNumberFormatter.parsePositiveDouble('٦٧٫٥'), 67.5);
      expect(ArabicNumberFormatter.parsePositiveDouble('٧٫٢'), 7.2);
      expect(ArabicNumberFormatter.parsePositiveDouble('٤٣'), 43.0);
      expect(ArabicNumberFormatter.parsePositiveDouble(' ٦٧.٥ '), 67.5);
    });

    test('parses standard Western numerals and comma decimals', () {
      expect(ArabicNumberFormatter.parsePositiveDouble('67.5'), 67.5);
      expect(ArabicNumberFormatter.parsePositiveDouble('7,2'), 7.2);
      expect(ArabicNumberFormatter.parsePositiveDouble('43'), 43.0);
    });

    test('rejects empty, non-numeric, zero, and negative values', () {
      expect(ArabicNumberFormatter.parsePositiveDouble(''), isNull);
      expect(ArabicNumberFormatter.parsePositiveDouble('abc'), isNull);
      expect(ArabicNumberFormatter.parsePositiveDouble('0'), isNull);
      expect(ArabicNumberFormatter.parsePositiveDouble('٠'), isNull);
      expect(ArabicNumberFormatter.parsePositiveDouble('-5'), isNull);
      expect(ArabicNumberFormatter.parsePositiveDouble('-٧٫٢'), isNull);
    });
  });
}
