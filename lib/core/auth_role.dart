enum UserRole {
  admin,
  operator;

  static UserRole fromRaw(String? raw) {
    if (raw != null && raw.trim().toLowerCase() == 'admin') {
      return UserRole.admin;
    }
    return UserRole.operator;
  }

  bool get isAdmin => this == UserRole.admin;

  String get label => isAdmin ? 'Admin' : 'Operator';

  /// Izin akses per fitur
  bool get canManageMasterSku => isAdmin;
  bool get canManageCategories => isAdmin;
  bool get canImportCsv => isAdmin;
  bool get canViewFinancials => isAdmin;
  bool get canAdjustBuyPrice => isAdmin;
  bool get canRecordStockMovement => true;
}

class UserProfileSession {
  final String userId;
  final UserRole role;
  final String displayName;
  final bool isActive;

  const UserProfileSession({
    required this.userId,
    required this.role,
    required this.displayName,
    required this.isActive,
  });

  factory UserProfileSession.fromRow(String uid, Map<String, dynamic> row) {
    final fullName = (row['full_name'] as String?)?.trim() ?? '';
    final username = (row['username'] as String?)?.trim() ?? '';
    final resolvedName = fullName.isNotEmpty
        ? fullName
        : (username.isNotEmpty ? username : 'Staf Gudang');

    return UserProfileSession(
      userId: uid,
      role: UserRole.fromRaw(row['role'] as String?),
      displayName: resolvedName,
      isActive: row['is_active'] == true,
    );
  }
}
