/// Model profil pengguna terautentikasi yang aman untuk lapisan UI.
/// Tidak pernah menyimpan hash password atau salt di dalam objek ini.
class AuthUser {
  final String id;
  final String fullName;
  final String username;
  final String email;
  final DateTime createdAt;

  const AuthUser({
    required this.id,
    required this.fullName,
    required this.username,
    required this.email,
    required this.createdAt,
  });

  String get initials {
    final parts = fullName.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return 'U';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  factory AuthUser.fromDbMap(Map<String, dynamic> map) {
    return AuthUser(
      id: map['id'].toString(),
      fullName: map['full_name']?.toString() ?? '',
      username: map['username']?.toString() ?? '',
      email: map['email']?.toString() ?? '',
      createdAt: DateTime.tryParse(map['created_at']?.toString() ?? '') ??
          DateTime.now(),
    );
  }
}
