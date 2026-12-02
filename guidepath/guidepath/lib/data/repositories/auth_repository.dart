class AuthRepository {
  const AuthRepository();

  Future<bool> login({required String email, required String password}) async {
    await Future<void>.delayed(const Duration(milliseconds: 800));
    return true;
  }

  Future<bool> register({
    required String name,
    required String email,
    required String password,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 800));
    return true;
  }

  Future<bool> sendResetLink({required String email}) async {
    await Future<void>.delayed(const Duration(milliseconds: 600));
    return true;
  }
}
