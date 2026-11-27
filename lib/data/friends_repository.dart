import 'dart:math';

class FriendGroupInfo {
  const FriendGroupInfo({
    required this.code,
    required this.name,
    required this.ownerId,
  });

  final String code;
  final String name;
  final String ownerId;
}

class FriendEntry {
  const FriendEntry(
    this.name,
    this.steps, {
    this.id = '',
    this.avatarBase64,
  });

  final String id;
  final String name;
  final int steps;
  final String? avatarBase64;

  FriendEntry copyWith({
    String? id,
    String? name,
    int? steps,
    String? avatarBase64,
  }) {
    return FriendEntry(
      name ?? this.name,
      steps ?? this.steps,
      id: id ?? this.id,
      avatarBase64: avatarBase64 ?? this.avatarBase64,
    );
  }
}

abstract class FriendsRepository {
  Future<FriendGroupInfo> createGroup({
    required String groupName,
    required String ownerId,
    required String ownerName,
    required int initialSteps,
    String? avatarBase64,
  });

  Future<FriendGroupInfo?> getGroupInfo(String groupCode);

  Future<FriendGroupInfo> joinGroup({
    required String groupCode,
    required String userId,
    required String userName,
    required int initialSteps,
    String? avatarBase64,
  });

  Future<List<FriendEntry>> leaderboard(String groupCode);

  Future<void> submitMySteps(
    String groupCode,
    String userId,
    String name,
    int steps, {
    String? avatarBase64,
  });

  Future<void> leaveAndDeleteMemberData({
    required String groupCode,
    required String userId,
  });
}

class FakeFriendsRepository implements FriendsRepository {
  FakeFriendsRepository([Object? _seed]);

  final Map<String, FriendGroupInfo> _groups = <String, FriendGroupInfo>{};
  final Map<String, Map<String, FriendEntry>> _membersByGroup =
      <String, Map<String, FriendEntry>>{};
  final Random _random = Random();

  String _generateGroupCode() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    for (var attempt = 0; attempt < 20; attempt++) {
      final code = List.generate(
        6,
        (_) => chars[_random.nextInt(chars.length)],
      ).join();
      if (!_groups.containsKey(code)) return code;
    }
    return 'GRP${_random.nextInt(900) + 100}';
  }

  @override
  Future<FriendGroupInfo> createGroup({
    required String groupName,
    required String ownerId,
    required String ownerName,
    required int initialSteps,
    String? avatarBase64,
  }) async {
    final code = _generateGroupCode();
    final info = FriendGroupInfo(
      code: code,
      name: groupName.trim().isEmpty ? 'Nhóm của $ownerName' : groupName.trim(),
      ownerId: ownerId,
    );
    _groups[code] = info;
    _membersByGroup[code] = {
      ownerId: FriendEntry(
        ownerName,
        initialSteps,
        id: ownerId,
        avatarBase64: avatarBase64,
      ),
    };
    return info;
  }

  @override
  Future<FriendGroupInfo?> getGroupInfo(String groupCode) async {
    return _groups[groupCode.trim().toUpperCase()];
  }

  @override
  Future<FriendGroupInfo> joinGroup({
    required String groupCode,
    required String userId,
    required String userName,
    required int initialSteps,
    String? avatarBase64,
  }) async {
    final code = groupCode.trim().toUpperCase();
    final info = _groups[code];
    if (info == null) {
      throw Exception('Mã nhóm "$code" không tồn tại.');
    }
    final map = _membersByGroup.putIfAbsent(code, () => <String, FriendEntry>{});
    final existing = map[userId];
    map[userId] = FriendEntry(
      userName,
      initialSteps,
      id: userId,
      avatarBase64: avatarBase64 ?? existing?.avatarBase64,
    );
    return info;
  }

  @override
  Future<List<FriendEntry>> leaderboard(String groupCode) async {
    final code = groupCode.trim().toUpperCase();
    final map = _membersByGroup[code];
    if (map == null) return <FriendEntry>[];
    final list = map.values.toList()
      ..sort((a, b) => b.steps.compareTo(a.steps));
    return list;
  }

  @override
  Future<void> submitMySteps(
    String groupCode,
    String userId,
    String name,
    int steps, {
    String? avatarBase64,
  }) async {
    final cleanGroup = groupCode.trim().toUpperCase();
    final cleanId = userId.trim();
    final cleanName = name.trim();
    if (cleanGroup.isEmpty || cleanId.isEmpty || cleanName.isEmpty) return;

    final map = _membersByGroup.putIfAbsent(cleanGroup, () => <String, FriendEntry>{});
    final existing = map[cleanId];
    map[cleanId] = FriendEntry(
      cleanName,
      steps,
      id: cleanId,
      avatarBase64: avatarBase64 ?? existing?.avatarBase64,
    );
  }

  @override
  Future<void> leaveAndDeleteMemberData({
    required String groupCode,
    required String userId,
  }) async {
    _membersByGroup[groupCode.trim().toUpperCase()]?.remove(userId);
  }
}
