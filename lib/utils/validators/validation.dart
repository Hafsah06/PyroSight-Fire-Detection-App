class TValidator {
  //empty text validation
  static String? validateEmptyText(String? fieldName, String? value) {
    if (value == null || value.isEmpty) {
      return '$fieldName is required';
    }
    return null;
  }

  // username validation
  static String? validateUsername(String? username) {
    if (username == null || username.isEmpty) {
      return 'Username is required.';
    }

    // Define a regular expression pattern for the username.
    const pattern = r"^[a-zA-Z0-9_-]{3,20}$";

    // Create a RegExp instance from the pattern.
    final regex = RegExp(pattern);

    // Use the hasMatch method to check if the username matches the pattern.
    bool isValid = regex.hasMatch(username);

    // Check if the username doesn't start or end with an underscore or hyphen.
    if (isValid) {
      isValid =
          !username.startsWith('_') &&
          !username.startsWith('-') &&
          !username.endsWith('_') &&
          !username.endsWith('-');
    }

    if (!isValid) {
      return 'Username is not valid.';
    }

    return null;
  }

  // email validation
  static String? validateEmail(String? value) {
    if (value == null || value.isEmpty) {
      return 'Email is required';
    }

    //regular xpression for validating email addresses
    final emailRegexExp = RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$');

    if (!emailRegexExp.hasMatch(value)) {
      return 'Invalid email address';
    }
    return null;
  }

  static String? validatePassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Password is required';
    }

    if (value.length < 6) {
      return 'Password must be at least 6 characters long';
    }

    //check for uppercase letters
    if (!value.contains(RegExp(r'[A-Z]'))) {
      return 'Password must contain at least one uppercase letter';
    }

    //check for numbers
    if (!value.contains(RegExp(r'[0-9]'))) {
      return 'Password must contain at least one number';
    }

    //check for special characters
    if (!value.contains(RegExp(r'[!@#$%^&*(),.?":{}|<>]'))) {
      return 'Password must contain at least one special character';
    }

    return null;
  }

  static String? validatePhoneNumber(String? value) {
    if (value == null || value.isEmpty) {
      return 'Phone number is required';
    }

    // Pakistani mobile numbers only: local (03XXXXXXXXX) or
    // international (+923XXXXXXXXX) format.
    final isLocalPrefix = value.startsWith('03');
    final isIntlPrefix = value.startsWith('+923');

    // check for a valid starting prefix
    if (!isLocalPrefix && !isIntlPrefix) {
      return 'Phone number must start with 03 (local) or +923 (international)';
    }

    if (isLocalPrefix) {
      // check for correct digit count -- local: 03 + 9 digits = 11 digits total
      if (!RegExp(r'^03\d{9}$').hasMatch(value)) {
        return 'Local phone number must be exactly 11 digits (03XXXXXXXXX)';
      }
    } else {
      // check for correct digit count -- international: +923 + 9 digits
      if (!RegExp(r'^\+923\d{9}$').hasMatch(value)) {
        return 'International phone number must be +923 followed by 9 digits (+923XXXXXXXXX)';
      }
    }

    return null;
  }
}
