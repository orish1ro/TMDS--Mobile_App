import 'package:flutter/services.dart';

class PasswordRuleCheck {
  const PasswordRuleCheck({required this.label, required this.passed});

  final String label;
  final bool passed;
}

abstract final class AppValidators {
  static const double maxMoneyAmount = 9999999.99;
  static const int maxReceiptPhotoBytes = 5 * 1024 * 1024; // 5 MB
  static const Set<String> allowedReceiptExtensions = {
    'jpg',
    'jpeg',
    'png',
    'webp',
    'heic',
  };

  static final RegExp _letterRegex = RegExp(r'\p{L}', unicode: true);
  static final RegExp _personNameCharsRegex = RegExp(
    r"^[\p{L}\s'\-.]+$",
    unicode: true,
  );
  static final RegExp _repeated4Regex = RegExp(r'(.)\1{3,}', unicode: true);
  static final RegExp _emailRegex = RegExp(
    r'^[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}$',
  );
  static final RegExp _phPlatePatternRegex = RegExp(
    r'^(?:[A-Z]{3}\d{3,4}|\d{3}[A-Z]{3}|\d{4}[A-Z]{2})$',
  );
  static final RegExp _vehiclePartRegex = RegExp(
    r'^[\p{L}\p{N}\s.\-]+$',
    unicode: true,
  );
  static final RegExp _payoutRefRegex = RegExp(r'^[A-Za-z0-9\s\-/]+$');
  static final RegExp _emojiOrControlRegex = RegExp(
    r'[\u0000-\u001F\u007F\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}]',
    unicode: true,
  );

  static const Set<String> _commonPasswords = {
    'password',
    'password1',
    'password123',
    '12345678',
    '123456789',
    'qwerty123',
    'admin123',
    'admin1234',
    'tmds1234',
    'tmds2026',
    'letmein1',
    'welcome1',
  };

  static const Set<String> _blockedPhoneSequences = {
    '09123456789',
    '09987654321',
  };

  /// Trims leading/trailing whitespace and collapses internal runs of spaces.
  static String collapseSpaces(String value) =>
      value.trim().replaceAll(RegExp(r'\s+'), ' ');

  /// Normalizes a person's name: collapses spaces and converts all-lower or
  /// all-upper names to Title Case while preserving intentional mixed case.
  static String normalizePersonName(String value) {
    final collapsed = collapseSpaces(value);
    if (collapsed.isEmpty) return collapsed;
    final isAllLower = collapsed == collapsed.toLowerCase();
    final isAllUpper = collapsed == collapsed.toUpperCase();
    if (!isAllLower && !isAllUpper) return collapsed;

    return collapsed
        .split(' ')
        .map((word) {
          if (word.isEmpty) return word;
          return word[0].toUpperCase() + word.substring(1).toLowerCase();
        })
        .join(' ');
  }

  /// Normalizes a valid Philippine mobile number to `09XXXXXXXXX`.
  /// Returns trimmed input if it does not match a known pattern.
  static String normalizePhMobile(String value) {
    final cleaned = value.replaceAll(RegExp(r'[\s\-()]'), '');
    if (cleaned.startsWith('+639') && cleaned.length == 13) {
      return '0${cleaned.substring(3)}';
    }
    if (cleaned.startsWith('639') && cleaned.length == 12) {
      return '0${cleaned.substring(2)}';
    }
    return cleaned;
  }

  /// Formats `09XXXXXXXXX` as `0912 345 6789` for display.
  static String formatPhMobileDisplay(String value) {
    final norm = normalizePhMobile(value);
    if (norm.length == 11 && norm.startsWith('09')) {
      return '${norm.substring(0, 4)} ${norm.substring(4, 7)} ${norm.substring(7)}';
    }
    return value.trim();
  }

  static String normalizeEmail(String value) => value.trim().toLowerCase();

  static String normalizePlate(String value) =>
      value.replaceAll(RegExp(r'[\s\-]'), '').toUpperCase();

  static String? personName(String? value, {String label = 'Name'}) {
    final trimmed = collapseSpaces(value ?? '');
    if (trimmed.isEmpty) return '$label is required';
    if (trimmed.length < 2 || trimmed.length > 60) {
      return '$label must be 2 to 60 characters';
    }
    if (!_personNameCharsRegex.hasMatch(trimmed)) {
      return '$label may only use letters, spaces, -, \', and .';
    }
    final letterCount = _letterRegex.allMatches(trimmed).length;
    if (letterCount < 2) {
      return '$label must contain at least 2 letters';
    }
    final words = trimmed.split(' ');
    for (final w in words) {
      if (!_letterRegex.hasMatch(w)) {
        return 'Each word in $label must contain a letter';
      }
    }
    if (_repeated4Regex.hasMatch(trimmed.toLowerCase())) {
      return 'Avoid 4 or more repeated characters in a row';
    }
    final lettersOnly = _letterRegex
        .allMatches(trimmed.toLowerCase())
        .map((m) => m.group(0)!)
        .toSet();
    if (lettersOnly.length <= 1) {
      return 'Enter a valid $label';
    }
    return null;
  }

  static String? phMobile(
    String? value, {
    bool required = true,
    String? optionalHint,
  }) {
    final raw = (value ?? '').trim();
    if (raw.isEmpty) {
      return required ? 'Mobile number is required' : null;
    }

    final stripped = raw.replaceAll(RegExp(r'[\s\-()]'), '');
    final validRawChars = RegExp(r'^\+?\d+$').hasMatch(stripped);
    if (!validRawChars) {
      return 'Use digits only (e.g. 0912 345 6789)${optionalHint ?? ''}';
    }

    final normalized = normalizePhMobile(stripped);
    if (!RegExp(r'^09\d{9}$').hasMatch(normalized)) {
      return 'Enter an 11-digit mobile number starting with 09${optionalHint ?? ''}';
    }

    // Reject all same digit after 09 (e.g. 09000000000, 09999999999),
    // known sequences, or short repeating digit patterns (e.g. 09121212121, 09123123123)
    final tail = normalized.substring(2);
    final tailDigits = tail.split('').toSet();
    if (tailDigits.length <= 1 ||
        _blockedPhoneSequences.contains(normalized) ||
        _isRepeatingPattern(normalized, maxPeriod: 4) ||
        _isRepeatingPattern(tail, maxPeriod: 4)) {
      return 'Enter a real mobile number${optionalHint ?? ''}';
    }

    return null;
  }

  static bool _isRepeatingPattern(String value, {int maxPeriod = 4}) {
    final len = value.length;
    for (int period = 1; period <= maxPeriod && period < len; period++) {
      final chunk = value.substring(0, period);
      final repeated = (chunk * ((len / period).ceil())).substring(0, len);
      if (value == repeated) return true;
    }
    return false;
  }

  static String? email(String? value) {
    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) return 'Email address is required';
    if (trimmed.contains(RegExp(r'\s'))) {
      return 'Email cannot contain spaces';
    }
    if (trimmed.length > 254) {
      return 'Email is too long (max 254 characters)';
    }
    if (!_emailRegex.hasMatch(trimmed)) {
      return 'Enter a valid email (e.g. name@example.com)';
    }
    return null;
  }

  static String? loginPassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Password is required';
    }
    return null;
  }

  static List<PasswordRuleCheck> passwordRuleChecks(
    String value, {
    String? email,
  }) {
    final localPart = (email ?? '').trim().split('@').first.toLowerCase();
    final containsEmailName =
        localPart.length >= 3 && value.toLowerCase().contains(localPart);
    return [
      PasswordRuleCheck(
        label: 'At least 8 characters',
        passed: value.length >= 8,
      ),
      PasswordRuleCheck(
        label: 'Uppercase & lowercase letters',
        passed:
            value.contains(RegExp(r'[A-Z]')) &&
            value.contains(RegExp(r'[a-z]')),
      ),
      PasswordRuleCheck(
        label: 'At least 1 number & 1 symbol',
        passed:
            value.contains(RegExp(r'[0-9]')) &&
            value.contains(RegExp(r'[^A-Za-z0-9\s]')),
      ),
      PasswordRuleCheck(
        label: 'No spaces & not your email/common password',
        passed:
            value.isNotEmpty &&
            !value.contains(RegExp(r'\s')) &&
            !containsEmailName &&
            !_commonPasswords.contains(value.toLowerCase()),
      ),
    ];
  }

  static double passwordStrengthScore(String value, {String? email}) {
    if (value.isEmpty) return 0;
    final checks = passwordRuleChecks(value, email: email);
    final passedCount = checks.where((c) => c.passed).length;
    return passedCount / checks.length;
  }

  static String? strongPassword(String? value, {String? email}) {
    final v = value ?? '';
    if (v.isEmpty) return 'New password is required';
    if (v.contains(RegExp(r'\s'))) return 'Password cannot contain spaces';
    if (v.length < 8) return 'Password must be at least 8 characters';
    if (!v.contains(RegExp(r'[A-Z]'))) {
      return 'Include at least 1 uppercase letter';
    }
    if (!v.contains(RegExp(r'[a-z]'))) {
      return 'Include at least 1 lowercase letter';
    }
    if (!v.contains(RegExp(r'[0-9]'))) return 'Include at least 1 number';
    if (!v.contains(RegExp(r'[^A-Za-z0-9\s]'))) {
      return 'Include at least 1 symbol (e.g. !@#\$)';
    }
    final localPart = (email ?? '').trim().split('@').first.toLowerCase();
    if (localPart.length >= 3 && v.toLowerCase().contains(localPart)) {
      return 'Password cannot contain your email name';
    }
    if (_commonPasswords.contains(v.toLowerCase())) {
      return 'Choose a stronger, less common password';
    }
    return null;
  }

  static String? confirmPassword(String? value, String password) {
    if (value == null || value.isEmpty) return 'Please confirm your password';
    if (value != password) return 'Passwords do not match';
    return null;
  }

  static String? phPlate(String? value) {
    final raw = (value ?? '').trim();
    if (raw.isEmpty) return null; // optional
    final cleaned = normalizePlate(raw);
    if (cleaned.length < 5 ||
        cleaned.length > 8 ||
        !_phPlatePatternRegex.hasMatch(cleaned)) {
      return 'Use a valid PH plate (ABC 1234, 123 ABC, or 1234 AB)';
    }
    return null;
  }

  static String? vehiclePart(
    String? value, {
    required String label,
    bool required = true,
  }) {
    final trimmed = collapseSpaces(value ?? '');
    if (trimmed.isEmpty) {
      return required ? '$label is required' : null;
    }
    if (trimmed.length > 40) {
      return '$label must be at most 40 characters';
    }
    if (!_vehiclePartRegex.hasMatch(trimmed)) {
      return '$label may only use letters, numbers, spaces, -, and .';
    }
    return null;
  }

  static String? optionalText(
    String? value, {
    required int maxLength,
    String label = 'Text',
  }) {
    final trimmed = collapseSpaces(value ?? '');
    if (trimmed.isEmpty) return null;
    if (trimmed.length > maxLength) {
      return '$label must be at most $maxLength characters';
    }
    if (RegExp(r'[\u0000-\u001F\u007F]').hasMatch(trimmed)) {
      return '$label contains invalid characters';
    }
    return null;
  }

  static String? requiredText(
    String? value, {
    required int maxLength,
    String label = 'Text',
  }) {
    final trimmed = collapseSpaces(value ?? '');
    if (trimmed.isEmpty) return '$label is required';
    return optionalText(value, maxLength: maxLength, label: label);
  }

  static String? moneyAmount(
    String? value, {
    String label = 'Amount',
    double? maxAllowed,
    String? maxErrorMessage,
    bool allowZero = false,
    bool allowEmpty = false,
  }) {
    final raw = (value ?? '').trim().replaceAll(',', '');
    if (raw.isEmpty) {
      return allowEmpty ? null : '$label is required';
    }
    if (raw.contains('e') || raw.contains('E')) {
      return 'Enter a valid numeric amount';
    }
    if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(raw)) {
      return 'Enter a valid amount (up to 2 decimals)';
    }
    final parsed = double.tryParse(raw);
    if (parsed == null) return 'Enter a valid numeric amount';
    if (allowZero ? parsed < 0 : parsed <= 0) {
      return allowZero
          ? '$label cannot be negative'
          : '$label must be greater than ₱0';
    }
    if (parsed > maxMoneyAmount) {
      return '$label cannot exceed ₱9,999,999.99';
    }
    if (maxAllowed != null && parsed > maxAllowed) {
      return maxErrorMessage ?? '$label cannot exceed the allowed limit';
    }
    return null;
  }

  static String? quantity(String? value, {String label = 'Qty'}) {
    final raw = (value ?? '').trim();
    if (raw.isEmpty) return 'Req';
    if (!RegExp(r'^\d+$').hasMatch(raw)) return 'Whole #';
    final parsed = int.tryParse(raw);
    if (parsed == null || parsed < 1 || parsed > 99999) {
      return '1–99,999';
    }
    return null;
  }

  static String? catalogName(
    String? value, {
    String label = 'Name',
    bool required = true,
  }) {
    final trimmed = collapseSpaces(value ?? '');
    if (trimmed.isEmpty) {
      return required ? '$label is required' : null;
    }
    if (trimmed.length < 2 || trimmed.length > 80) {
      return '$label must be 2 to 80 characters';
    }
    if (_emojiOrControlRegex.hasMatch(trimmed)) {
      return '$label cannot contain emoji or control characters';
    }
    if (!_letterRegex.hasMatch(trimmed)) {
      return '$label must contain at least one letter';
    }
    return null;
  }

  static String? payoutReference(String? value) {
    final trimmed = collapseSpaces(value ?? '');
    if (trimmed.isEmpty) return null;
    if (trimmed.length > 40) {
      return 'Reference must be at most 40 characters';
    }
    if (!_payoutRefRegex.hasMatch(trimmed)) {
      return 'Use letters, numbers, spaces, - or / only';
    }
    return null;
  }

  static String? requiredSelection(
    String? value, {
    String message = 'Please select an option',
  }) {
    if (value == null || value.trim().isEmpty) return message;
    return null;
  }

  static String? newPasswordDifferentFromCurrent(
    String? value,
    String currentPassword, {
    String? email,
  }) {
    final strongErr = strongPassword(value, email: email);
    if (strongErr != null) return strongErr;
    if ((value ?? '') == currentPassword) {
      return 'New password must be different from your current password';
    }
    return null;
  }

  static String? dateRange(DateTime? start, DateTime? end) {
    if (start == null || end == null) return null;
    final startDay = DateTime(start.year, start.month, start.day);
    final endDay = DateTime(end.year, end.month, end.day);
    if (startDay.isAfter(endDay)) {
      return 'Start date cannot be after end date';
    }
    return null;
  }

  static String? receiptPhotoFile(String fileName, int byteLength) {
    final dotIdx = fileName.lastIndexOf('.');
    final ext = dotIdx != -1 ? fileName.substring(dotIdx + 1).toLowerCase() : '';
    if (!allowedReceiptExtensions.contains(ext)) {
      return 'Select an image file (JPG, PNG, WEBP, or HEIC)';
    }
    if (byteLength > maxReceiptPhotoBytes) {
      return 'Receipt photo must be 5 MB or smaller';
    }
    return null;
  }

  static String deriveEmployeeId(String name) =>
      collapseSpaces(name).toLowerCase().replaceAll(' ', '_');

  static String? uniqueEmployeeName(
    String? value,
    Iterable<({String id, String name})> existing, {
    String? excludeId,
  }) {
    final baseErr = personName(value, label: 'Employee name');
    if (baseErr != null) return baseErr;
    final norm = collapseSpaces(value!).toLowerCase();
    final derivedId = deriveEmployeeId(value);
    for (final emp in existing) {
      if (excludeId != null && emp.id == excludeId) continue;
      final empNorm = collapseSpaces(emp.name).toLowerCase();
      if (empNorm == norm || emp.id.toLowerCase() == derivedId) {
        return 'An employee named "${collapseSpaces(emp.name)}" already exists';
      }
    }
    return null;
  }

  static String? uniqueMasterServiceName(
    String? value,
    String category,
    Iterable<({String id, String name, String category})> existing, {
    String? excludeId,
  }) {
    final baseErr = catalogName(value, label: 'Service name');
    if (baseErr != null) return baseErr;
    final normName = collapseSpaces(value!).toLowerCase();
    final normCat = collapseSpaces(category).toLowerCase();
    for (final ms in existing) {
      if (excludeId != null && ms.id == excludeId) continue;
      if (collapseSpaces(ms.name).toLowerCase() == normName &&
          collapseSpaces(ms.category).toLowerCase() == normCat) {
        return 'A service with this name already exists in $category';
      }
    }
    return null;
  }

  static String? uniqueProductName(
    String? value,
    int currentIndex,
    List<String> allNames,
  ) {
    final baseErr = catalogName(value, label: 'Product name');
    if (baseErr != null) return baseErr;
    final norm = collapseSpaces(value!).toLowerCase();
    for (int i = 0; i < allNames.length; i++) {
      if (i == currentIndex) continue;
      if (collapseSpaces(allNames[i]).toLowerCase() == norm) {
        return 'Duplicate product name';
      }
    }
    return null;
  }

  static String? payoutAmount(
    String? value, {
    required int selectedJobsCount,
  }) {
    final baseErr = moneyAmount(
      value,
      label: 'Amount given',
      allowZero: true,
    );
    if (baseErr != null) return baseErr;
    final raw = (value ?? '').trim().replaceAll(',', '');
    final parsed = double.tryParse(raw) ?? 0.0;
    if (parsed <= 0 && selectedJobsCount == 0) {
      return 'Enter an amount or select at least one job';
    }
    return null;
  }
}

abstract final class AppFormatters {
  static List<TextInputFormatter> phMobile() => [
    FilteringTextInputFormatter.allow(RegExp(r'[\d\s\-()+]')),
    LengthLimitingTextInputFormatter(16),
  ];

  static List<TextInputFormatter> decimalMoney() => [
    FilteringTextInputFormatter.allow(RegExp(r'[\d.,]')),
    _MaxTwoDecimalsFormatter(),
    LengthLimitingTextInputFormatter(14),
  ];

  static List<TextInputFormatter> digitsOnly({int maxLength = 5}) => [
    FilteringTextInputFormatter.digitsOnly,
    LengthLimitingTextInputFormatter(maxLength),
  ];

  static List<TextInputFormatter> uppercasePlate() => [
    FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9\s\-]')),
    _UpperCaseFormatter(),
    LengthLimitingTextInputFormatter(10),
  ];
}

class _UpperCaseFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    return newValue.copyWith(text: newValue.text.toUpperCase());
  }
}

class _MaxTwoDecimalsFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = newValue.text;
    final dotIndex = text.indexOf('.');
    if (dotIndex != -1) {
      // Disallow multiple dots or >2 decimal places
      if (text.indexOf('.', dotIndex + 1) != -1) return oldValue;
      if (text.length - dotIndex - 1 > 2) return oldValue;
    }
    return newValue;
  }
}
