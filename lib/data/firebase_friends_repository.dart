import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'friends_repository.dart';

class FirebaseFriendsRepository implements FriendsRepository {
  FirebaseFriendsRepository({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  String _generateCode() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final rand = Random.secure();
    return List.generate(6, (_) => chars[rand.nextInt(chars.length)]).join();
  }

  Future<String> _fetchUserAvatarBase64(String userId) async {
    if (userId.trim().isEmpty) return '';
    try {
      final snap = await _firestore.collection('users').doc(userId).get();
      return ((snap.data()?['avatarBase64'] as String?) ?? '').trim();
    } catch (_) {
      return '';
    }
  }

  @override
  Future<FriendGroupInfo> createGroup({
    required String groupName,
    required String ownerId,
    required String ownerName,
    required int initialSteps,
    String? avatarBase64,
  }) async {
    final cleanName =
        groupName.trim().isEmpty ? 'Nhóm của $ownerName' : groupName.trim();

    var code = _generateCode();
    var groupRef = _firestore.collection('friend_groups').doc(code);

    for (var i = 0; i < 10; i++) {
      final snap = await groupRef.get();
      if (!snap.exists) break;
      code = _generateCode();
      groupRef = _firestore.collection('friend_groups').doc(code);
    }

    var resolvedAvatar = (avatarBase64 ?? '').trim();
    if (resolvedAvatar.isEmpty) {
      resolvedAvatar = await _fetchUserAvatarBase64(ownerId);
    }

    await groupRef.set({
      'code': code,
      'name': cleanName,
      'ownerId': ownerId,
      'ownerName': ownerName,
      'createdAt': FieldValue.serverTimestamp(),
    });

    await groupRef.collection('members').doc(ownerId).set({
      'id': ownerId,
      'name': ownerName,
      'steps': initialSteps,
      if (resolvedAvatar.isNotEmpty) 'avatarBase64': resolvedAvatar,
      'updatedAt': FieldValue.serverTimestamp(),
    });

    return FriendGroupInfo(
      code: code,
      name: cleanName,
      ownerId: ownerId,
    );
  }

  @override
  Future<FriendGroupInfo?> getGroupInfo(String groupCode) async {
    final cleanGroup = groupCode.trim().toUpperCase();
    if (cleanGroup.isEmpty) return null;

    final snap =
        await _firestore.collection('friend_groups').doc(cleanGroup).get();
    if (!snap.exists) return null;

    final data = snap.data()!;
    return FriendGroupInfo(
      code: cleanGroup,
      name: (data['name'] as String?) ?? 'Nhóm $cleanGroup',
      ownerId: (data['ownerId'] as String?) ?? '',
    );
  }

  @override
  Future<FriendGroupInfo> joinGroup({
    required String groupCode,
    required String userId,
    required String userName,
    required int initialSteps,
    String? avatarBase64,
  }) async {
    final cleanGroup = groupCode.trim().toUpperCase();
    if (cleanGroup.isEmpty) {
      throw Exception('Vui lòng nhập mã nhóm.');
    }

    final info = await getGroupInfo(cleanGroup);
    if (info == null) {
      throw Exception(
          'Mã nhóm "$cleanGroup" không tồn tại. Hãy kiểm tra lại mã mời từ bạn bè.');
    }

    var resolvedAvatar = (avatarBase64 ?? '').trim();
    if (resolvedAvatar.isEmpty) {
      resolvedAvatar = await _fetchUserAvatarBase64(userId);
    }

    await _firestore
        .collection('friend_groups')
        .doc(cleanGroup)
        .collection('members')
        .doc(userId)
        .set({
      'id': userId,
      'name': userName,
      'steps': initialSteps,
      if (resolvedAvatar.isNotEmpty) 'avatarBase64': resolvedAvatar,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    return info;
  }

  @override
  Future<List<FriendEntry>> leaderboard(String groupCode) async {
    final cleanGroup = groupCode.trim().toUpperCase();
    if (cleanGroup.isEmpty) {
      return <FriendEntry>[];
    }

    final groupSnap =
        await _firestore.collection('friend_groups').doc(cleanGroup).get();
    if (!groupSnap.exists) {
      return <FriendEntry>[];
    }

    final snapshot = await _firestore
        .collection('friend_groups')
        .doc(cleanGroup)
        .collection('members')
        .orderBy('steps', descending: true)
        .get();

    final entries = await Future.wait(
      snapshot.docs.map((doc) async {
        final data = doc.data();
        var base64Img = ((data['avatarBase64'] as String?) ?? '').trim();

        if (base64Img.isEmpty) {
          base64Img = await _fetchUserAvatarBase64(doc.id);
        }

        return FriendEntry(
          data['name'] as String? ?? 'Người dùng',
          (data['steps'] as num?)?.toInt() ?? 0,
          id: doc.id,
          avatarBase64: base64Img.isNotEmpty ? base64Img : null,
        );
      }),
    );

    return entries;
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

    final groupRef = _firestore.collection('friend_groups').doc(cleanGroup);
    final groupSnap = await groupRef.get();
    if (!groupSnap.exists) return;

    var resolvedAvatar = (avatarBase64 ?? '').trim();
    if (resolvedAvatar.isEmpty) {
      resolvedAvatar = await _fetchUserAvatarBase64(cleanId);
    }

    await groupRef.collection('members').doc(cleanId).set({
      'id': cleanId,
      'name': cleanName,
      'steps': steps,
      if (resolvedAvatar.isNotEmpty) 'avatarBase64': resolvedAvatar,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  @override
  Future<void> leaveAndDeleteMemberData({
    required String groupCode,
    required String userId,
  }) async {
    final cleanGroup = groupCode.trim().toUpperCase();
    final cleanId = userId.trim();
    if (cleanGroup.isEmpty || cleanId.isEmpty) return;

    await _firestore
        .collection('friend_groups')
        .doc(cleanGroup)
        .collection('members')
        .doc(cleanId)
        .delete();
  }
}
