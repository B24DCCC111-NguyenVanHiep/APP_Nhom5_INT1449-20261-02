class AppUser {
  const AppUser({
    required this.id,
    required this.name,
    required this.email,
  });

  final String id;
  final String name;
  final String email;

  String get displayName => name;
  String? get walletAddress => null;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'displayName': name,
        'email': email,
      };

  factory AppUser.fromJson(Map<String, dynamic> json) => AppUser(
        id: json['id'] as String? ?? 'user_id',
        name: json['name'] as String? ?? json['displayName'] as String? ?? 'Người dùng',
        email: json['email'] as String? ?? '',
      );

  @override
  bool operator ==(Object other) =>
      other is AppUser &&
      other.id == id &&
      other.name == name &&
      other.email == email;

  @override
  int get hashCode => Object.hash(id, name, email);

  @override
  String toString() =>
      'AppUser(id: $id, name: $name, email: $email)';
}
