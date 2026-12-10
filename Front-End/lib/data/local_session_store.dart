class LocalSessionStore {
  static String scopeKey(String email) =>
      Uri.encodeComponent(email.trim().toLowerCase());

  static String profileNameKey(String scope) => 'user_name_${scopeKey(scope)}';
  static String profilePhoneKey(String scope) =>
      'user_phone_${scopeKey(scope)}';
  static String profileImageKey(String scope) =>
      'profile_image_path_${scopeKey(scope)}';
  static String paymentMethodKey(String scope) =>
      'selected_payment_method_${scopeKey(scope)}';
}
