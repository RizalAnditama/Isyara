class UserProfile {
  final String name;
  final String username;
  final String email;
  final String passwordHash;
  final bool isGuest;
  final String authProvider; // 'email' | 'google' | 'guest' | 'local'
  final bool profileCompleted;
  final DateTime createdAt;

  const UserProfile({
    required this.name,
    required this.username,
    this.email = '',
    this.passwordHash = '',
    this.isGuest = false,
    this.authProvider = 'local',
    this.profileCompleted = true,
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

  UserProfile copyWith({
    String? name,
    String? username,
    String? email,
    String? passwordHash,
    bool? isGuest,
    String? authProvider,
    bool? profileCompleted,
    DateTime? createdAt,
  }) {
    return UserProfile(
      name: name ?? this.name,
      username: username ?? this.username,
      email: email ?? this.email,
      passwordHash: passwordHash ?? this.passwordHash,
      isGuest: isGuest ?? this.isGuest,
      authProvider: authProvider ?? this.authProvider,
      profileCompleted: profileCompleted ?? this.profileCompleted,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'username': username,
      'email': email,
      'passwordHash': passwordHash,
      'isGuest': isGuest,
      'authProvider': authProvider,
      'profileCompleted': profileCompleted,
      'createdAt': createdAt.toIso8601String(),
    };
  }

  factory UserProfile.fromMap(Map<String, dynamic> map) {
    return UserProfile(
      name: (map['name'] as String? ?? '').trim(),
      username: (map['username'] as String? ?? '').trim().toLowerCase(),
      email: (map['email'] as String? ?? '').trim().toLowerCase(),
      passwordHash: map['passwordHash'] as String? ?? '',
      isGuest: map['isGuest'] as bool? ?? false,
      authProvider: (map['authProvider'] as String? ?? 'local').trim(),
      profileCompleted: map['profileCompleted'] as bool? ?? true,
      createdAt:
          DateTime.tryParse(map['createdAt'] as String? ?? '') ?? DateTime.now(),
    );
  }
}
