import 'package:characters/characters.dart';

/// Validation and safe string-formatting utilities for contacts.
class ContactValidators {
  ContactValidators._();

  static final RegExp _emailRegex = RegExp(
    r'^[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}$',
  );

  /// Validates that a contact name is non-empty and reasonably bounded.
  static String? validateName(String? value, {String fieldLabel = 'Name'}) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return '$fieldLabel is required';
    }
    if (trimmed.characters.length < 2) {
      return '$fieldLabel must be at least 2 characters';
    }
    if (trimmed.characters.length > 80) {
      return '$fieldLabel must be 80 characters or fewer';
    }
    return null;
  }

  /// Validates optional last name (still enforces length limit if provided).
  static String? validateOptionalLastName(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    if (trimmed.characters.length > 80) {
      return 'Last name must be 80 characters or fewer';
    }
    return null;
  }

  /// Validates an email address (required, valid format).
  static String? validateEmail(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Email is required';
    }
    if (!_emailRegex.hasMatch(trimmed)) {
      return 'Enter a valid email address';
    }
    return null;
  }

  /// Validates a phone number (required, 7-18 digits, valid phone characters).
  static String? validatePhone(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Phone number is required';
    }
    if (!RegExp(r'^[+\d\s\-().]+$').hasMatch(trimmed)) {
      return 'Phone contains invalid characters';
    }
    final digitsOnly = trimmed.replaceAll(RegExp(r'\D'), '');
    if (digitsOnly.length < 7 || digitsOnly.length > 15) {
      return 'Enter a valid phone number (7–15 digits)';
    }
    return null;
  }

  /// Safely extracts up to 2 grapheme-cluster initials without breaking emojis
  /// or surrogate pairs.
  static String safeInitials(String fullName) {
    final parts = fullName
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) {
      return parts.first.characters.take(2).toString().toUpperCase();
    }
    final first = parts.first.characters.firstOrNull ?? '';
    final last = parts.last.characters.firstOrNull ?? '';
    final combined = '$first$last'.trim();
    return combined.isEmpty ? '?' : combined.toUpperCase();
  }
}
