enum UserRole {
  superAdmin('super_admin'),
  admin('admin'),
  siteManager('site_manager'),
  viewer('viewer');

  final String value;
  const UserRole(this.value);

  bool get canEdit => this == UserRole.superAdmin || this == UserRole.admin || this == UserRole.siteManager;
  bool get canDelete => this == UserRole.superAdmin || this == UserRole.admin;
  bool get isAdmin => this == UserRole.superAdmin || this == UserRole.admin;
  bool get isSuperAdmin => this == UserRole.superAdmin;

  static UserRole fromString(String roleStr) {
    return UserRole.values.firstWhere((r) => r.value == roleStr, orElse: () => UserRole.viewer);
  }
}

class User {
  final String id;
  final String name;
  final String? phone;
  final String? email;
  final UserRole role;
  final String preferredLang;

  User({
    required this.id,
    required this.name,
    this.phone,
    this.email,
    required this.role,
    this.preferredLang = 'en',
  });

  factory User.fromJson(Map<String, dynamic> json) {
    return User(
      id: (json['id'] ?? json['_id'] ?? '').toString(),
      name: (json['name'] ?? 'User').toString(),
      phone: json['phone']?.toString(),
      email: json['email']?.toString(),
      role: UserRole.fromString((json['role'] ?? 'viewer').toString()),
      preferredLang: (json['preferred_lang'] ?? json['preferredLang'] ?? 'en').toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'phone': phone,
      'email': email,
      'role': role.value,
      'preferred_lang': preferredLang,
    };
  }

  String get displayIdentifier => phone ?? email ?? 'Unknown';
}
