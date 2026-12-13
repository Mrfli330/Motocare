class UserModel {
  final int? id;
  final String fullName;
  final String email;
  final String passwordHash;
  final String? passwordSalt; // Salt untuk bcrypt (nullable untuk kompatibilitas SHA-256 lama)
  final String?
  recoveryCode; // Recovery code untuk reset password (nullable untuk akun lama)
  final List<String> roles; // e.g. ['user'], ['owner'], ['user', 'owner']
  final String createdAt;

  UserModel({
    this.id,
    required this.fullName,
    required this.email,
    required this.passwordHash,
    this.passwordSalt,
    this.recoveryCode,
    required this.roles,
    required this.createdAt,
  });

  bool get isOwner => roles.contains("owner");
  bool get isUser => roles.contains("user");

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'full_name': fullName,
      'email': email,
      'password_hash': passwordHash,
      'password_salt': passwordSalt,
      'recovery_code': recoveryCode,
      'roles': roles.join(','),
      'created_at': createdAt,
    };
  }

  factory UserModel.fromMap(Map<String, dynamic> map) {
    final rolesRaw = map['roles'] as String?;
    final roles = rolesRaw == null || rolesRaw.isEmpty
        ? <String>['user']
        : rolesRaw.split(',').where((r) => r.trim().isNotEmpty).toList();
    return UserModel(
      id: map['id'] as int?,
      fullName: map['full_name'] as String,
      email: map['email'] as String,
      passwordHash: map['password_hash'] as String,
      passwordSalt: map['password_salt'] as String?,
      recoveryCode: map['recovery_code'] as String?,
      roles: roles,
      createdAt: map['created_at'] as String,
    );
  }

  UserModel copyWith({
    int? id,
    String? fullName,
    String? email,
    String? passwordHash,
    String? Function()? passwordSalt,
    String? Function()? recoveryCode,
    List<String>? roles,
    String? createdAt,
  }) {
    return UserModel(
      id: id ?? this.id,
      fullName: fullName ?? this.fullName,
      email: email ?? this.email,
      passwordHash: passwordHash ?? this.passwordHash,
      passwordSalt: passwordSalt != null ? passwordSalt() : this.passwordSalt,
      recoveryCode: recoveryCode != null ? recoveryCode() : this.recoveryCode,
      roles: roles ?? this.roles,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
