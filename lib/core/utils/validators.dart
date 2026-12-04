class Validators {
  const Validators._();

  static final RegExp _emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  static final RegExp _phoneRegex = RegExp(r'^\+?[\d\s\-()]{7,20}$');

  static String? name(String? value) {
    if (value == null || value.trim().length < 3) {
      return 'Please enter your full name';
    }
    return null;
  }

  static String? email(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Please enter your email';
    }
    if (!_emailRegex.hasMatch(value.trim())) {
      return 'Please enter a valid email';
    }
    return null;
  }

  static String? password(String? value) {
    if (value == null || value.isEmpty) {
      return 'Please enter your password';
    }
    if (value.length < 6) {
      return 'Password must be at least 6 characters';
    }
    return null;
  }

  static String? phone(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Please enter a phone number';
    }
    final String trimmed = value.trim();
    final int digitCount = trimmed.replaceAll(RegExp(r'\D'), '').length;
    if (!_phoneRegex.hasMatch(trimmed) || digitCount < 7) {
      return 'Please enter a valid phone number';
    }
    return null;
  }

  static String? nonEmpty(String? value, String fieldLabel) {
    if (value == null || value.trim().isEmpty) {
      return 'Please enter $fieldLabel';
    }
    return null;
  }
}
