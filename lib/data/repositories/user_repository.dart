import "../models/user_model.dart";
import "../../services/auth_service.dart";

class UserRepository {
  final AuthService _authService = AuthService();

  Future<UserModel?> login(String email, String password) async {
    return _authService.login(email, password);
  }

  Future<UserModel?> register({
    required String fullName,
    required String email,
    required String password,
  }) async {
    return _authService.registerUser(
      fullName: fullName,
      email: email,
      password: password,
    );
  }

  Future<UserModel?> getCurrentUser() async {
    return _authService.getCurrentUser();
  }

  Future<void> logout() async {
    await _authService.logout();
  }
}
