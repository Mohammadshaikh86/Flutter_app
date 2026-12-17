import 'package:flutter_test/flutter_test.dart';
import 'package:contacts_manager/core/utils/contact_validators.dart';

void main() {
  group('ContactValidators', () {
    test('validateName rejects empty, single char, and overly long names', () {
      expect(ContactValidators.validateName(''), isNotNull);
      expect(ContactValidators.validateName('   '), isNotNull);
      expect(ContactValidators.validateName('A'), isNotNull);
      expect(ContactValidators.validateName('A' * 81), isNotNull);
      expect(ContactValidators.validateName('Ada Lovelace'), isNull);
    });

    test('validateEmail rejects malformed emails and accepts valid ones', () {
      expect(ContactValidators.validateEmail(''), isNotNull);
      expect(ContactValidators.validateEmail('not-an-email'), isNotNull);
      expect(ContactValidators.validateEmail('user@domain'), isNotNull);
      expect(ContactValidators.validateEmail('ada@analytical.org'), isNull);
    });

    test('validatePhone rejects short/invalid phones and accepts valid ones', () {
      expect(ContactValidators.validatePhone(''), isNotNull);
      expect(ContactValidators.validatePhone('123'), isNotNull);
      expect(ContactValidators.validatePhone('abc-1234567'), isNotNull);
      expect(ContactValidators.validatePhone('+1 (555) 234-5678'), isNull);
    });

    test('safeInitials handles normal names, single names, emojis, and empty', () {
      expect(ContactValidators.safeInitials(''), '?');
      expect(ContactValidators.safeInitials('Ada'), 'AD');
      expect(ContactValidators.safeInitials('Ada Lovelace'), 'AL');
      expect(ContactValidators.safeInitials('Ada Mary Lovelace'), 'AL');
      expect(ContactValidators.safeInitials('🚀 Space Cadet'), '🚀C');
    });
  });
}
