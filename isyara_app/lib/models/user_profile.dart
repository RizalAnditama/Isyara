class UserProfile {
  final String name;
  final String username;
  final String passwordHash;
  final DateTime createdAt;

  const UserProfile({
    required this.name,
    required this.username,
    required this.passwordHash,
    required this.createdAt,
  });

  String get initials {
    final parts =
        name.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    if (parts.isEmpty) {
      return username.isNotEmpty ? username[0].toUpperCase() : '?';
    }
    if (parts.length == 1) {
      return parts.first[0].toUpperCase();
    }
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'username': username,
      'passwordHash': passwordHash,
      'createdAt': createdAt.toIso8601String(),
    };
  }

  factory UserProfile.fromMap(Map<String, dynamic> map) {
    return UserProfile(
      name: (map['name'] as String? ?? '').trim(),
      username: (map['username'] as String? ?? '').trim().toLowerCase(),
      passwordHash: map['passwordHash'] as String? ?? '',
      createdAt:
          DateTime.tryParse(map['createdAt'] as String? ?? '') ?? DateTime.now(),
    );
  }
}
