import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:sqflite/sqflite.dart';

import '../data/auth_repository.dart';
import '../data/friends_repository.dart';
import '../logic/steps_controller.dart';
import '../models/app_user.dart';
import 'stepflow_theme.dart';

class FriendsScreen extends StatefulWidget {
  const FriendsScreen({
    super.key,
    this.repository,
    this.initialGroupCode = '',
  });

  final FriendsRepository? repository;
  final String initialGroupCode;

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

enum _ScreenStatus { noGroup, loading, success, error }

class _SavedGroupItem {
  const _SavedGroupItem({required this.code, required this.name});

  final String code;
  final String name;

  Map<String, dynamic> toJson() => {'code': code, 'name': name};

  factory _SavedGroupItem.fromJson(Map<String, dynamic> json) =>
      _SavedGroupItem(
        code: (json['code'] ?? '').toString().trim().toUpperCase(),
        name: (json['name'] ?? '').toString().trim(),
      );
}

class _FriendsScreenState extends State<FriendsScreen> {
  late final TextEditingController _joinCodeController;

  AppUser? _currentUser;
  String? _myAvatarBase64;
  FriendGroupInfo? _activeGroup;
  _ScreenStatus _status = _ScreenStatus.loading;
  List<FriendEntry> _leaderboard = <FriendEntry>[];
  List<_SavedGroupItem> _joinedGroups = <_SavedGroupItem>[];
  String? _errorMessage;
  bool _isSubmitting = false;
  bool _showAllMembers = false;

  FriendsRepository get _repo {
    if (widget.repository != null) return widget.repository!;
    try {
      return Provider.of<FriendsRepository>(context, listen: false);
    } catch (_) {
      return FakeFriendsRepository();
    }
  }

  @override
  void initState() {
    super.initState();
    _joinCodeController =
        TextEditingController(text: widget.initialGroupCode.trim());
    _initScreen();
  }

  @override
  void dispose() {
    _joinCodeController.dispose();
    super.dispose();
  }

  Future<File?> _localFile(String fileName) async {
    if (kIsWeb) return null;
    try {
      final dbPath = await getDatabasesPath();
      return File(p.join(dbPath, fileName));
    } catch (_) {
      return null;
    }
  }

  Future<void> _loadMyAvatarBase64(String userId) async {
    try {
      final file = await _localFile('profile_$userId.json');
      if (file == null || !await file.exists()) return;
      final raw = await file.readAsString();
      if (raw.isEmpty) return;
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final b64 = (data['avatarBase64'] as String?) ?? '';
      if (mounted) {
        setState(() => _myAvatarBase64 = b64.isNotEmpty ? b64 : null);
      }
    } catch (_) {}
  }

  Future<String?> _readSavedGroupCode() async {
    try {
      final file = await _localFile('saved_group_code.json');
      if (file == null || !await file.exists()) return null;
      final data = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      final code = (data['groupCode'] as String?)?.trim().toUpperCase() ?? '';
      return code.isNotEmpty ? code : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> _writeSavedGroupCode(String? code) async {
    try {
      final file = await _localFile('saved_group_code.json');
      if (file == null) return;
      final clean = code?.trim().toUpperCase() ?? '';
      if (clean.isEmpty) {
        if (await file.exists()) await file.delete();
        return;
      }
      await file.writeAsString(jsonEncode({'groupCode': clean}));
    } catch (_) {}
  }

  Future<void> _loadJoinedGroups(String userId) async {
  try {
    final file = await _localFile('joined_groups_$userId.json');
    if (file == null || !await file.exists()) return;
    final raw = await file.readAsString();
    if (raw.isEmpty) return;
    final decoded = jsonDecode(raw) as List;
    final list = [
      for (final item in decoded)
        if (item is Map)
          _SavedGroupItem.fromJson(
            Map.from(item).cast<String, dynamic>(),
          ),
    ].where((e) => e.code.isNotEmpty).toList();
    if (mounted) setState(() => _joinedGroups = list);
  } catch (_) {}
}

  Future<void> _saveJoinedGroups(List<_SavedGroupItem> list) async {
    final userId = _currentUser?.id ?? 'default';
    try {
      final file = await _localFile('joined_groups_$userId.json');
      if (file != null) {
        await file.writeAsString(jsonEncode(list.map((e) => e.toJson()).toList()));
      }
    } catch (_) {}
  }

  Future<void> _upsertJoinedGroup(FriendGroupInfo info) async {
    final code = info.code.trim().toUpperCase();
    if (code.isEmpty) return;
    final updated = List<_SavedGroupItem>.from(_joinedGroups)
      ..removeWhere((g) => g.code == code);
    updated.insert(
      0,
      _SavedGroupItem(
        code: code,
        name: info.name.trim().isEmpty ? 'Nhóm $code' : info.name.trim(),
      ),
    );
    if (mounted) setState(() => _joinedGroups = updated);
    await _saveJoinedGroups(updated);
  }

  int _todaySteps() {
    try {
      return Provider.of<StepsController>(context, listen: false).todaySteps;
    } catch (_) {
      return 0;
    }
  }

  Future<void> _initScreen() async {
    final savedCode = await _readSavedGroupCode();
    final initialCode = _joinCodeController.text.isNotEmpty
        ? _joinCodeController.text.toUpperCase()
        : savedCode;

    if (!mounted) return;
    AppUser? user;
    try {
      final authRepo = Provider.of<AuthRepository>(context, listen: false);
      user = await authRepo.getCurrentUser();
    } catch (_) {}

    if (!mounted) return;
    setState(() => _currentUser = user);

    if (user != null) {
      await _loadMyAvatarBase64(user.id);
      await _loadJoinedGroups(user.id);
    }

    if (initialCode != null && initialCode.isNotEmpty) {
      await _enterGroup(initialCode, silentError: true);
    } else if (mounted) {
      setState(() => _status = _ScreenStatus.noGroup);
    }
  }

  Future<void> _showCreateGroupDialog() async {
    if (_isSubmitting) return;
    final nameCtrl = TextEditingController();

    final groupName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Tạo nhóm so tài mới',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        content: TextField(
          controller: nameCtrl,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            labelText: 'Tên nhóm',
            hintText: 'VD: Bước chân cuối tuần, Lớp D24...',
            prefixIcon: const Icon(
              Icons.groups_outlined,
              color: StepFlowTheme.primaryDark,
            ),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          ),
          onSubmitted: (val) => Navigator.of(ctx).pop(val.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(null),
            child: const Text('Hủy'),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: StepFlowTheme.primary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () => Navigator.of(ctx).pop(nameCtrl.text.trim()),
            icon: const Icon(Icons.add_circle_outline, size: 18),
            label: const Text('Tạo nhóm'),
          ),
        ],
      ),
    );

    Future<void>.delayed(const Duration(milliseconds: 250), nameCtrl.dispose);
    if (groupName == null || !mounted) return;

    final userId = _currentUser?.id ?? 'local_user';
    final userName =
        (_currentUser?.name.isNotEmpty ?? false) ? _currentUser!.name : 'Bạn';
    await _loadMyAvatarBase64(userId);
    if (!mounted) return;

    setState(() {
      _isSubmitting = true;
      _status = _ScreenStatus.loading;
    });

    try {
      final created = await _repo.createGroup(
        groupName: groupName,
        ownerId: userId,
        ownerName: userName,
        initialSteps: _todaySteps(),
        avatarBase64: _myAvatarBase64,
      );
      await _writeSavedGroupCode(created.code);
      await _upsertJoinedGroup(created);
      if (!mounted) return;
      setState(() {
        _activeGroup = created;
        _showAllMembers = false;
        _isSubmitting = false;
      });
      await _loadLeaderboard();
      if (mounted) _showShareGroupDialog(created);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _status = _ScreenStatus.error;
        _errorMessage = 'Không thể tạo nhóm: $e';
      });
    }
  }

  Future<void> _showJoinByCodeDialog() async {
    final codeCtrl = TextEditingController(text: _joinCodeController.text);
    final code = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Nhập mã nhóm',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        content: TextField(
          controller: codeCtrl,
          textCapitalization: TextCapitalization.characters,
          decoration: InputDecoration(
            labelText: 'Mã mời nhóm (VD: A8K9P2)',
            prefixIcon: const Icon(
              Icons.vpn_key_outlined,
              color: StepFlowTheme.primaryDark,
            ),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          ),
          onSubmitted: (val) => Navigator.pop(ctx, val.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Hủy'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: StepFlowTheme.primary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () => Navigator.pop(ctx, codeCtrl.text.trim()),
            child: const Text('Tham gia'),
          ),
        ],
      ),
    );
    Future<void>.delayed(const Duration(milliseconds: 250), codeCtrl.dispose);
    if (code != null && code.isNotEmpty) {
      _joinCodeController.text = code;
      await _enterGroup(code);
    }
  }

  Future<void> _enterGroup(String rawCode, {bool silentError = false}) async {
    final code = rawCode.trim().toUpperCase();
    if (code.isEmpty) {
      if (!silentError) {
        _showSnack('Vui lòng nhập mã nhóm để tham gia.');
      }
      return;
    }

    final userId = _currentUser?.id ?? 'local_user';
    final userName =
        (_currentUser?.name.isNotEmpty ?? false) ? _currentUser!.name : 'Bạn';
    await _loadMyAvatarBase64(userId);
    if (!mounted) return;

    setState(() {
      _isSubmitting = true;
      _status = _ScreenStatus.loading;
      _errorMessage = null;
    });

    try {
      final info = await _repo.joinGroup(
        groupCode: code,
        userId: userId,
        userName: userName,
        initialSteps: _todaySteps(),
        avatarBase64: _myAvatarBase64,
      );
      await _writeSavedGroupCode(info.code);
      await _upsertJoinedGroup(info);
      if (!mounted) return;
      setState(() {
        _activeGroup = info;
        _showAllMembers = false;
        _isSubmitting = false;
      });
      await _loadLeaderboard();
    } catch (e) {
      await _writeSavedGroupCode(null);
      if (!mounted) return;
      setState(() {
        _activeGroup = null;
        _isSubmitting = false;
        _status = _ScreenStatus.noGroup;
      });
      if (!silentError) {
        _showSnack(
          e.toString().replaceFirst('Exception: ', ''),
          isError: true,
        );
      }
    }
  }

  Future<void> _removeJoinedGroup(String code, String groupName) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Xóa nhóm & dữ liệu?',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        content: Text(
          'Bạn có chắc muốn xóa nhóm "$groupName" ($code)? Dữ liệu của bạn trong nhóm này sẽ bị xóa.',
          style: const TextStyle(fontSize: 13, color: StepFlowTheme.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red.shade600,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Xóa nhóm'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;

    final normalized = code.trim().toUpperCase();
    final userId = _currentUser?.id;
    if (userId != null && userId.isNotEmpty) {
      try {
        await (_repo as dynamic).leaveAndDeleteMemberData(
          groupCode: normalized,
          userId: userId,
        );
      } catch (_) {}
    }

    final updated = List<_SavedGroupItem>.from(_joinedGroups)
      ..removeWhere((g) => g.code == normalized);
    if (mounted) setState(() => _joinedGroups = updated);
    await _saveJoinedGroups(updated);

    if (_activeGroup?.code.toUpperCase() == normalized) {
      await _writeSavedGroupCode(null);
      if (!mounted) return;
      setState(() {
        _activeGroup = null;
        _leaderboard = <FriendEntry>[];
        _status = _ScreenStatus.noGroup;
      });
    }
    if (mounted) _showSnack('Đã xóa nhóm "$groupName".');
  }

  Future<void> _showAllJoinedGroupsSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: StepFlowTheme.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Các nhóm đã tham gia',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    FilledButton.tonalIcon(
                      style: FilledButton.styleFrom(
                        backgroundColor: StepFlowTheme.primarySoft,
                        foregroundColor: StepFlowTheme.primaryDark,
                        shape: const StadiumBorder(),
                      ),
                      onPressed: () {
                        Navigator.pop(ctx);
                        _showPlusMenuSheet();
                      },
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text(
                        'Thêm nhóm',
                        style: TextStyle(
                            fontSize: 12, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (_joinedGroups.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(20),
                    child: Center(
                      child: Text(
                        'Bạn chưa tham gia nhóm nào.',
                        style: TextStyle(color: StepFlowTheme.textSecondary),
                      ),
                    ),
                  )
                else
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.of(ctx).size.height * 0.45,
                    ),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: _joinedGroups.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (_, index) {
                        final item = _joinedGroups[index];
                        final isCurrent =
                            _activeGroup?.code.toUpperCase() == item.code;
                        return ListTile(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                            side: BorderSide(
                              color: isCurrent
                                  ? StepFlowTheme.primary
                                  : StepFlowTheme.border,
                            ),
                          ),
                          tileColor: isCurrent
                              ? const Color(0xFFE8F7EE)
                              : const Color(0xFFF8FAFC),
                          leading: CircleAvatar(
                            backgroundColor: isCurrent
                                ? StepFlowTheme.primary
                                : StepFlowTheme.primarySoft,
                            child: Icon(
                              Icons.groups_rounded,
                              size: 19,
                              color: isCurrent
                                  ? Colors.white
                                  : StepFlowTheme.primaryDark,
                            ),
                          ),
                          title: Text(
                            item.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          subtitle: Text('Mã nhóm: ${item.code}'),
                          trailing: IconButton(
                            icon: Icon(
                              Icons.delete_outline_rounded,
                              color: Colors.red.shade600,
                            ),
                            onPressed: () async {
                              await _removeJoinedGroup(item.code, item.name);
                              if (ctx.mounted) setSheetState(() {});
                            },
                          ),
                          onTap: () {
                            Navigator.pop(ctx);
                            if (!isCurrent) _enterGroup(item.code);
                          },
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showPlusMenuSheet() async {
    if (_isSubmitting) return;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: StepFlowTheme.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Nhóm so tài bạn bè',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: StepFlowTheme.primarySoft,
                  child: Icon(
                    Icons.add_circle_outline_rounded,
                    color: StepFlowTheme.primaryDark,
                  ),
                ),
                title: const Text(
                  'Tạo nhóm mới',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: const Text('Tạo phòng riêng và lấy mã mời'),
                onTap: () {
                  Navigator.pop(ctx);
                  _showCreateGroupDialog();
                },
              ),
              ListTile(
                leading: CircleAvatar(
                  backgroundColor:
                      StepFlowTheme.accentBlue.withValues(alpha: 0.12),
                  child: const Icon(
                    Icons.vpn_key_outlined,
                    color: StepFlowTheme.accentBlue,
                  ),
                ),
                title: const Text(
                  'Nhập mã nhóm',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: const Text('Tham gia nhóm có sẵn qua mã mời'),
                onTap: () {
                  Navigator.pop(ctx);
                  _showJoinByCodeDialog();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showShareGroupDialog(FriendGroupInfo group) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.check_circle_rounded, color: StepFlowTheme.primary),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Mã mời nhóm',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Nhóm "${group.name}". Gửi mã dưới đây cho bạn bè:',
              style: const TextStyle(
                fontSize: 13,
                color: StepFlowTheme.textSecondary,
              ),
            ),
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
              decoration: BoxDecoration(
                color: StepFlowTheme.primarySoft,
                borderRadius: BorderRadius.circular(14),
              ),
              child: SelectableText(
                group.code,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 4,
                  color: StepFlowTheme.primaryDark,
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Đóng'),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: StepFlowTheme.primary,
            ),
            onPressed: () async {
              Navigator.of(ctx).pop();
              await Clipboard.setData(
                ClipboardData(
                  text:
                      'Tham gia nhóm "${group.name}" trên StepFlow! Mã nhóm: ${group.code}',
                ),
              );
              if (mounted) _showSnack('Đã sao chép mã nhóm ${group.code}!');
            },
            icon: const Icon(Icons.copy_rounded, size: 18),
            label: const Text('Sao chép mã'),
          ),
        ],
      ),
    );
  }

  Future<void> _loadLeaderboard() async {
    if (_activeGroup == null) return;
    setState(() {
      _status = _ScreenStatus.loading;
      _errorMessage = null;
    });
    try {
      final list = await _repo.leaderboard(_activeGroup!.code);
      if (!mounted) return;
      setState(() {
        _leaderboard = list;
        _status = _ScreenStatus.success;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _status = _ScreenStatus.error;
        _errorMessage = 'Không thể tải bảng xếp hạng: $e';
      });
    }
  }

  Future<void> _syncMySteps({bool showFeedback = false}) async {
    if (_activeGroup == null) return;
    final userId = _currentUser?.id ?? 'local_user';
    final userName =
        (_currentUser?.name.isNotEmpty ?? false) ? _currentUser!.name : 'Bạn';
    await _loadMyAvatarBase64(userId);
    if (!mounted) return;
    final steps = _todaySteps();

    try {
      await _repo.submitMySteps(
        _activeGroup!.code,
        userId,
        userName,
        steps,
        avatarBase64: _myAvatarBase64,
      );
      if (!mounted) return;
      if (showFeedback) {
        _showSnack(
          'Đã đồng bộ ${StepFlowTheme.formatDots(steps)} bước lên nhóm "${_activeGroup!.name}"!',
        );
      }
      await _loadLeaderboard();
    } catch (e) {
      if (mounted && showFeedback) {
        _showSnack('Lỗi đồng bộ số bước: $e', isError: true);
      }
    }
  }

  void _showSnack(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red.shade700 : StepFlowTheme.primaryDark,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  String _rankSubtitle(int rank, FriendEntry entry, int leaderSteps) {
    if (rank == 1) return 'Dẫn đầu bảng';
    final gap = (leaderSteps - entry.steps).clamp(0, 9999999);
    if (rank == 2) return 'Cách hạng 1: ${StepFlowTheme.formatDots(gap)} bước';
    if (rank == 3) return 'Bám sát phía sau';
    return 'Đang tăng tốc';
  }

  Widget _buildPlusButton() {
    return InkWell(
      onTap: _showPlusMenuSheet,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        width: 34,
        height: 34,
        decoration: const BoxDecoration(
          color: Color(0xFFF1F5F9),
          shape: BoxShape.circle,
        ),
        child: const Icon(
          Icons.add_rounded,
          size: 20,
          color: StepFlowTheme.textPrimary,
        ),
      ),
    );
  }

  Widget _buildTopHeader({bool showRefresh = false}) {
    return Row(
      children: [
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'STEPFLOW',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.2,
                  color: StepFlowTheme.primaryDark,
                ),
              ),
              Text(
                'Bạn bè',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: StepFlowTheme.textPrimary,
                ),
              ),
            ],
          ),
        ),
        FilledButton.tonalIcon(
          style: FilledButton.styleFrom(
            backgroundColor: Colors.white,
            foregroundColor: StepFlowTheme.primaryDark,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            side: const BorderSide(color: StepFlowTheme.border),
            shape: const StadiumBorder(),
          ),
          onPressed: _showAllJoinedGroupsSheet,
          icon: const Icon(Icons.folder_shared_outlined, size: 17),
          label: Text(
            'Nhóm của tôi (${_joinedGroups.length})',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
          ),
        ),
        if (showRefresh) ...[
          const SizedBox(width: 6),
          IconButton(
            tooltip: 'Làm mới',
            onPressed: () => _syncMySteps(),
            icon: const Icon(Icons.refresh_rounded, size: 20),
            style: IconButton.styleFrom(
              backgroundColor: Colors.white,
              side: const BorderSide(color: StepFlowTheme.border),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildNoGroupCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: StepFlowTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: const BoxDecoration(
                  color: StepFlowTheme.primarySoft,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.groups_rounded,
                  size: 19,
                  color: StepFlowTheme.primaryDark,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Thử thách nhóm bạn bè',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ),
              _buildPlusButton(),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Tạo nhóm mới hoặc nhập mã mời để so tài cùng bạn bè',
            style: TextStyle(fontSize: 12, color: StepFlowTheme.textSecondary),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: StepFlowTheme.primary,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: const StadiumBorder(),
                  ),
                  onPressed: _isSubmitting ? null : _showCreateGroupDialog,
                  icon: const Icon(Icons.add_circle_outline, size: 18),
                  label: const Text(
                    'Tạo nhóm mới',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFF1F5F9),
                    foregroundColor: StepFlowTheme.textPrimary,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: const StadiumBorder(),
                  ),
                  onPressed: _isSubmitting ? null : _showJoinByCodeDialog,
                  icon: const Icon(Icons.vpn_key_outlined, size: 18),
                  label: const Text(
                    'Nhập mã nhóm',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMemberRow(
    int rank,
    FriendEntry entry,
    bool isMe,
    int leaderSteps,
  ) {
    final medalColor = rank == 1
        ? const Color(0xFFEAB308)
        : (rank == 2
            ? Colors.blueGrey.shade300
            : (rank == 3 ? const Color(0xFFD97706) : null));

    final rawAvatarB64 = (entry.avatarBase64 != null &&
            entry.avatarBase64!.isNotEmpty)
        ? entry.avatarBase64
        : (isMe ? _myAvatarBase64 : null);

    Uint8List? avatarBytes;
    if (rawAvatarB64 != null && rawAvatarB64.isNotEmpty) {
      try {
        avatarBytes = base64Decode(rawAvatarB64);
      } catch (_) {}
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: isMe
            ? const Color(0xFFE8F7EE)
            : (rank == 1 ? const Color(0xFFF3F6FA) : Colors.transparent),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 24,
            child: Center(
              child: medalColor != null
                  ? Icon(Icons.military_tech_rounded,
                      color: medalColor, size: 20)
                  : Text(
                      '$rank',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: StepFlowTheme.textSecondary,
                      ),
                    ),
            ),
          ),
          const SizedBox(width: 8),
          CircleAvatar(
            radius: 20,
            backgroundColor: isMe
                ? StepFlowTheme.primary.withValues(alpha: 0.22)
                : const Color(0xFFE8EEF5),
            backgroundImage:
                avatarBytes != null ? MemoryImage(avatarBytes) : null,
            child: avatarBytes == null
                ? Text(
                    entry.name.isNotEmpty
                        ? entry.name.trim()[0].toUpperCase()
                        : 'U',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                      color: isMe
                          ? StepFlowTheme.primaryDark
                          : const Color(0xFF475569),
                    ),
                  )
                : null,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        entry.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: isMe
                              ? StepFlowTheme.primaryDark
                              : StepFlowTheme.textPrimary,
                        ),
                      ),
                    ),
                    if (isMe) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: StepFlowTheme.primaryDark,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Text(
                          'BẠN',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  _rankSubtitle(rank, entry, leaderSteps),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: isMe
                        ? StepFlowTheme.primaryDark
                        : StepFlowTheme.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                StepFlowTheme.formatDots(entry.steps),
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: isMe
                      ? StepFlowTheme.primaryDark
                      : StepFlowTheme.textPrimary,
                ),
              ),
              const Text(
                'bước',
                style: TextStyle(
                  fontSize: 10,
                  color: StepFlowTheme.textSecondary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLeaderboardCard() {
    final group = _activeGroup!;
    final leaderSteps =
        _leaderboard.isNotEmpty ? _leaderboard.first.steps : 0;
    final visibleList = _showAllMembers
        ? _leaderboard
        : (_leaderboard.length > 4
            ? _leaderboard.sublist(0, 4)
            : _leaderboard);

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: StepFlowTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: const BoxDecoration(
                  color: StepFlowTheme.primarySoft,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.groups_rounded,
                  size: 19,
                  color: StepFlowTheme.primaryDark,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Thử thách nhóm bạn bè',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ),
              _buildPlusButton(),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Giải đấu "${group.name}" • Mã nhóm: ${group.code}',
            style: const TextStyle(fontSize: 12, color: StepFlowTheme.textSecondary),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFF1F5F9),
                    foregroundColor: StepFlowTheme.textPrimary,
                    shape: const StadiumBorder(),
                  ),
                  onPressed: () async {
                    await Clipboard.setData(
                      ClipboardData(
                        text:
                            'Tham gia nhóm "${group.name}" trên StepFlow! Mã nhóm: ${group.code}',
                      ),
                    );
                    if (mounted) _showSnack('Đã sao chép lời mời nhóm ${group.code}!');
                  },
                  icon: const Icon(Icons.share_outlined, size: 17),
                  label: const Text(
                    'Mời bạn bè',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFF1F5F9),
                    foregroundColor: StepFlowTheme.textPrimary,
                    shape: const StadiumBorder(),
                  ),
                  onPressed: _showAllJoinedGroupsSheet,
                  icon: const Icon(Icons.groups_2_outlined, size: 17),
                  label: Text(
                    'Nhóm (${_joinedGroups.length})',
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (_leaderboard.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: Text(
                  'Chưa có thành viên nào trong nhóm',
                  style: TextStyle(color: StepFlowTheme.textSecondary),
                ),
              ),
            )
          else
            Column(
              children: List.generate(visibleList.length, (i) {
                final entry = visibleList[i];
                final isMe =
                    _currentUser != null && entry.id == _currentUser!.id;
                return _buildMemberRow(i + 1, entry, isMe, leaderSteps);
              }),
            ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFF1F5F9),
                    foregroundColor: StepFlowTheme.primaryDark,
                    shape: const StadiumBorder(),
                  ),
                  onPressed: () => _showSnack(
                    'Đã gửi lời cổ vũ tới nhóm "${group.name}"!',
                  ),
                  icon: const Icon(Icons.favorite_border_rounded, size: 17),
                  label: const Text(
                    'Cổ vũ bạn bè',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.tonal(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFF1F5F9),
                    foregroundColor: StepFlowTheme.textPrimary,
                    shape: const StadiumBorder(),
                  ),
                  onPressed: () =>
                      setState(() => _showAllMembers = !_showAllMembers),
                  child: Text(
                    _showAllMembers ? 'Thu gọn' : 'Xem toàn bộ',
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    switch (_status) {
      case _ScreenStatus.noGroup:
        return _buildNoGroupCard();
      case _ScreenStatus.loading:
        return Container(
          padding: const EdgeInsets.symmetric(vertical: 48),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: StepFlowTheme.border),
          ),
          child: const Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 12),
              Text(
                'Đang tải bảng xếp hạng...',
                style: TextStyle(fontSize: 13, color: StepFlowTheme.textSecondary),
              ),
            ],
          ),
        );
      case _ScreenStatus.error:
        return Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: StepFlowTheme.border),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline_rounded,
                  size: 44, color: Colors.redAccent),
              const SizedBox(height: 10),
              Text(
                _errorMessage ?? 'Đã xảy ra lỗi.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 13, color: StepFlowTheme.textSecondary),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: StepFlowTheme.primary,
                  shape: const StadiumBorder(),
                ),
                onPressed: _loadLeaderboard,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Thử lại'),
              ),
            ],
          ),
        );
      case _ScreenStatus.success:
        return _activeGroup == null
            ? _buildNoGroupCard()
            : _buildLeaderboardCard();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => _syncMySteps(),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
            children: [
              _buildTopHeader(showRefresh: _activeGroup != null),
              const SizedBox(height: 14),
              _buildBody(),
            ],
          ),
        ),
      ),
      floatingActionButton: _activeGroup != null
          ? FloatingActionButton.extended(
              backgroundColor: StepFlowTheme.primary,
              foregroundColor: Colors.white,
              onPressed: () => _syncMySteps(showFeedback: true),
              icon: const Icon(Icons.sync_rounded),
              label: const Text(
                'Đồng bộ bước của tôi',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            )
          : null,
    );
  }
}
