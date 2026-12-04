import 'package:epub_ink_reader/src/presentation/localization/app_strings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final english = AppStrings.tables['en']!;
  final placeholder = RegExp(r'\{(\w+)\}');

  for (final code in AppStrings.supportedLanguageCodes) {
    test('$code has every English key with the same placeholders', () {
      final table = AppStrings.tables[code]!;
      expect(table.keys.toSet(), english.keys.toSet());
      for (final key in english.keys) {
        final want = placeholder.allMatches(english[key]!).map((m) => m[1]).toSet();
        final got = placeholder.allMatches(table[key]!).map((m) => m[1]).toSet();
        expect(got, want, reason: '$code.$key');
        expect(table[key]!.trim(), isNotEmpty, reason: '$code.$key');
      }
    });
  }

  test('every supported language has a display name', () {
    expect(AppStrings.languageNames.keys.toSet(), AppStrings.supportedLanguageCodes.toSet());
  });
}
