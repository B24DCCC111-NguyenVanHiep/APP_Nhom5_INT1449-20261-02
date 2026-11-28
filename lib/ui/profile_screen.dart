import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:sqflite/sqflite.dart';

import '../data/step_repository.dart';
import '../logic/auth_controller.dart';
import '../logic/steps_controller.dart';
import '../models/daily_steps.dart';
import 'auth_screen.dart';
import 'stepflow_theme.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final ImagePicker _picker = ImagePicker();

  String? _customName;
  String? _avatarBase64;
  Uint8List? _avatarBytes;
  String? _loadedUserId;
  int _loadToken = 0;

  static Uint8List? _decodeAvatar(String? b64) {
    if (b64 == null || b64.isEmpty) return null;
    try {
      return base64Decode(b64);
    } catch (_) {
      return null;
    }
  }

  int _allTimeSteps = 0;
  int _streakDays = 0;
  int? _lastSyncedTodaySteps;

  Future<File?> _getProfileFile(String userId) async {
    if (kIsWeb) return null;
    try {
      final dbPath = await getDatabasesPath();
      return File(p.join(dbPath, 'profile_$userId.json'));
    } catch (_) {
      return null;
    }
  }

  Future<void> _loadUserData(String userId, int currentTodaySteps) async {
    final needReloadProfile = _loadedUserId != userId;
    final needReloadStats =
        needReloadProfile || _lastSyncedTodaySteps != currentTodaySteps;

    if (!needReloadProfile && !needReloadStats) return;
    _loadedUserId = userId;
    _lastSyncedTodaySteps = currentTodaySteps;

    if (needReloadProfile) {
      final token = ++_loadToken;
      String? name;
      String? b64;
      try {
        final file = await _getProfileFile(userId);
        if (file != null && await file.exists()) {
          final content = await file.readAsString();
          if (content.isNotEmpty) {
            final data = jsonDecode(content) as Map<String, dynamic>;
            name = data['name'] as String?;
            b64 = data['avatarBase64'] as String?;
          }
        }
      } catch (_) {}

      if ((b64 == null || b64.isEmpty) && userId != 'default') {
        try {
          final snap = await FirebaseFirestore.instance
              .collection('users')
              .doc(userId)
              .get();
          final remote = snap.data();
          final remoteAvatar = (remote?['avatarBase64'] as String?) ?? '';
          if (remoteAvatar.isNotEmpty) b64 = remoteAvatar;
          if (name == null || name.isEmpty) {
            final remoteName = (remote?['name'] as String?) ?? '';
            if (remoteName.isNotEmpty) name = remoteName;
          }
        } catch (_) {}
      }

      if (!mounted || token != _loadToken) return;
      setState(() {
        _customName = (name != null && name.isNotEmpty) ? name : null;
        _avatarBase64 = (b64 != null && b64.isNotEmpty) ? b64 : null;
        _avatarBytes = _decodeAvatar(_avatarBase64);
      });
    }

    try {
      if (!mounted) return;
      final repo = Provider.of<StepRepository>(context, listen: false);
      final today = DailySteps.dayOf(DateTime.now());
      final from = today.subtract(const Duration(days: 365));
      final records = await repo.getRange(from, today);

      final mapByDay = <DateTime, int>{};
      int total = 0;
      for (final item in records) {
        final d = DailySteps.dayOf(item.date);
        mapByDay[d] = item.steps;
        total += item.steps;
      }
      if ((mapByDay[today] ?? 0) < currentTodaySteps) {
        total += currentTodaySteps - (mapByDay[today] ?? 0);
        mapByDay[today] = currentTodaySteps;
      }

      int streak = 0;
      DateTime cursor = today;
      if ((mapByDay[today] ?? 0) == 0) {
        cursor = today.subtract(const Duration(days: 1));
      }
      while ((mapByDay[cursor] ?? 0) > 0) {
        streak++;
        cursor = cursor.subtract(const Duration(days: 1));
      }

      if (!mounted) return;
      setState(() {
        _allTimeSteps = total;
        _streakDays = streak;
      });
    } catch (_) {}
  }

  Future<void> _saveLocalProfile({
    required String userId,
    String? name,
    String? avatarBase64,
  }) async {
    try {
      final file = await _getProfileFile(userId);
      if (file == null) return;
      await file.writeAsString(jsonEncode({
        'name': name ?? _customName ?? '',
        'avatarBase64': avatarBase64 ?? _avatarBase64 ?? '',
      }));
    } catch (_) {}
  }

  Future<void> _triggerAlertFeedback() async {
    try {
      await HapticFeedback.heavyImpact();
    } catch (_) {}
  }

  String _formatCompactSteps(int steps) {
    if (steps >= 10000) {
      return '${(steps / 1000).toStringAsFixed(1)}k';
    }
    return StepFlowTheme.formatDots(steps);
  }

  void _showPersonalInfoSheet({
    required String userId,
    required String displayName,
    required String email,
  }) {
    _triggerAlertFeedback();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Thông tin cá nhân',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              _InfoRow(label: 'Họ và tên', value: displayName),
              _InfoRow(
                label: 'Email đăng nhập',
                value: email.isNotEmpty ? email : 'Chưa cập nhật',
              ),
              _InfoRow(label: 'Mã tài khoản', value: userId),
              _InfoRow(
                label: 'Tổng quãng đường tích lũy',
                value:
                    '${(_allTimeSteps * StepsController.kmPerStep).toStringAsFixed(1)} km',
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showEditProfileDialog({
    required String userId,
    required String currentName,
    required AuthController? authCtrl,
  }) async {
    await _triggerAlertFeedback();
    if (!mounted) return;

    final nameCtrl = TextEditingController(text: currentName);
    Uint8List? draftBytes = _avatarBytes;
    bool avatarChanged = false;
    bool isSaving = false;
    bool isPickingPhoto = false;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) {
          final hasDraftPhoto = draftBytes != null;

          return AlertDialog(
            title: const Text('Chỉnh sửa'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    radius: 42,
                    backgroundColor: StepFlowTheme.primary,
                    backgroundImage:
                        hasDraftPhoto ? MemoryImage(draftBytes!) : null,
                    child: !hasDraftPhoto
                        ? Text(
                            (nameCtrl.text.trim().isNotEmpty
                                    ? nameCtrl.text.trim()[0]
                                    : (currentName.isNotEmpty
                                        ? currentName[0]
                                        : 'U'))
                                .toUpperCase(),
                            style: const TextStyle(
                              fontSize: 30,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          )
                        : null,
                  ),
                  const SizedBox(height: 8),
                  TextButton.icon(
                    onPressed: (isSaving || isPickingPhoto)
                        ? null
                        : () async {
                            setDialogState(() => isPickingPhoto = true);
                            try {
                              final XFile? picked = await _picker.pickImage(
                                source: ImageSource.gallery,
                                maxWidth: 320,
                                maxHeight: 320,
                                imageQuality: 60,
                              );
                              if (picked != null) {
                                final bytes = await picked.readAsBytes();
                                if (dialogCtx.mounted) {
                                  setDialogState(() {
                                    draftBytes = bytes;
                                    avatarChanged = true;
                                  });
                                }
                              }
                            } catch (e) {
                              if (dialogCtx.mounted) {
                                ScaffoldMessenger.of(dialogCtx).showSnackBar(
                                  SnackBar(
                                    content:
                                        Text('Không thể mở thư viện ảnh: $e'),
                                    backgroundColor: Colors.red.shade700,
                                  ),
                                );
                              }
                            } finally {
                              if (dialogCtx.mounted) {
                                setDialogState(() => isPickingPhoto = false);
                              }
                            }
                          },
                    icon: isPickingPhoto
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.photo_library_outlined, size: 18),
                    label: const Text('Tải ảnh lên từ máy'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: nameCtrl,
                    textCapitalization: TextCapitalization.words,
                    enabled: !isSaving,
                    onChanged: (_) {
                      if (dialogCtx.mounted) setDialogState(() {});
                    },
                    decoration: const InputDecoration(
                      labelText: 'Tên hiển thị',
                      prefixIcon: Icon(Icons.person_outline),
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: (isSaving || isPickingPhoto)
                    ? null
                    : () => Navigator.of(dialogCtx).pop(),
                child: const Text('Hủy'),
              ),
              FilledButton(
                onPressed: (isSaving || isPickingPhoto)
                    ? null
                    : () async {
                        final newName = nameCtrl.text.trim();
                        if (newName.isEmpty) return;

                        if (dialogCtx.mounted) {
                          setDialogState(() => isSaving = true);
                        }

                        String? newAvatarBase64 = _avatarBase64;
                        if (avatarChanged && draftBytes != null) {
                          newAvatarBase64 = base64Encode(draftBytes!);
                        }

                        await _saveLocalProfile(
                          userId: userId,
                          name: newName,
                          avatarBase64: newAvatarBase64 ?? '',
                        );

                        try {
                          final fbUser = FirebaseAuth.instance.currentUser;
                          if (fbUser != null) {
                            await fbUser.updateDisplayName(newName);
                            await FirebaseFirestore.instance
                                .collection('users')
                                .doc(fbUser.uid)
                                .set({
                              'name': newName,
                              if (newAvatarBase64 != null &&
                                  newAvatarBase64.isNotEmpty)
                                'avatarBase64': newAvatarBase64,
                              'updatedAt': FieldValue.serverTimestamp(),
                            }, SetOptions(merge: true));
                          }
                        } catch (_) {}

                        try {
                          await authCtrl?.start();
                        } catch (_) {}

                        if (mounted) {
                          setState(() {
                            _customName = newName;
                            _avatarBase64 = newAvatarBase64;
                            _avatarBytes = _decodeAvatar(newAvatarBase64);
                          });
                        }

                        if (dialogCtx.mounted) {
                          Navigator.of(dialogCtx).pop();
                        }

                        if (mounted) {
                          await _triggerAlertFeedback();
                          if (!mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Đã lưu ảnh đại diện và tên!'),
                              backgroundColor: StepFlowTheme.primaryDark,
                            ),
                          );
                        }
                      },
                child: isSaving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Lưu thay đổi'),
              ),
            ],
          );
        },
      ),
    );

    Future<void>.delayed(const Duration(milliseconds: 250), nameCtrl.dispose);
  }

  @override
  Widget build(BuildContext context) {
    final sc = context.watch<StepsController>();
    AuthController? authCtrl;
    try {
      authCtrl = context.watch<AuthController>();
    } catch (_) {}

    final user = authCtrl?.user;
    final userId = (user != null && user.id.isNotEmpty) ? user.id : 'default';
    _loadUserData(userId, sc.todaySteps);

    final baseName =
        (user != null && user.name.isNotEmpty) ? user.name : 'Người dùng';
    final displayName = _customName ?? baseName;
    final displayEmail =
        (user != null && user.email.isNotEmpty) ? user.email : '';

    final avatarBytes = _avatarBytes;
    final totalKm = (_allTimeSteps * StepsController.kmPerStep)
        .toStringAsFixed(1)
        .replaceAll('.', ',');

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            const Text(
              'STEPFLOW',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.2,
                color: StepFlowTheme.primaryDark,
              ),
            ),
            const Text(
              'Cá nhân',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: StepFlowTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 14),

            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: StepFlowTheme.border),
              ),
              child: Column(
                children: [
                  CircleAvatar(
                    radius: 38,
                    backgroundColor: StepFlowTheme.primary,
                    backgroundImage:
                        avatarBytes != null ? MemoryImage(avatarBytes) : null,
                    child: avatarBytes == null
                        ? Text(
                            displayName.isNotEmpty
                                ? displayName[0].toUpperCase()
                                : 'U',
                            style: const TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          )
                        : null,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    displayName,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (displayEmail.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      displayEmail,
                      style: const TextStyle(
                        fontSize: 12,
                        color: StepFlowTheme.textSecondary,
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: () => _showEditProfileDialog(
                      userId: userId,
                      currentName: displayName,
                      authCtrl: authCtrl,
                    ),
                    icon: const Icon(Icons.edit_outlined, size: 16),
                    label: const Text('Chỉnh sửa'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            Row(
              children: [
                Expanded(
                  child: _SummaryStatCard(
                    title: 'Tổng bước',
                    value: _formatCompactSteps(_allTimeSteps),
                    unit: 'bước chân',
                    icon: Icons.directions_walk_rounded,
                    color: StepFlowTheme.primary,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _SummaryStatCard(
                    title: 'Quãng đường',
                    value: totalKm,
                    unit: 'km hoàn thành',
                    icon: Icons.route_rounded,
                    color: StepFlowTheme.accentBlue,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _SummaryStatCard(
                    title: 'Chuỗi ngày',
                    value: '$_streakDays',
                    unit: 'ngày liên tục',
                    icon: Icons.local_fire_department_rounded,
                    color: StepFlowTheme.accentAmber,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            Material(
              color: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: const BorderSide(color: StepFlowTheme.border),
              ),
              child: Column(
                children: [
                  ListTile(
                    leading: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: StepFlowTheme.accentBlue.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.badge_outlined,
                        color: StepFlowTheme.accentBlue,
                        size: 20,
                      ),
                    ),
                    title: const Text(
                      'Thông tin cá nhân',
                      style:
                          TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                    ),
                    subtitle: Text(
                      displayEmail.isNotEmpty
                          ? '$displayName • $displayEmail'
                          : displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12),
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => _showPersonalInfoSheet(
                      userId: userId,
                      displayName: displayName,
                      email: displayEmail,
                    ),
                  ),
                  const Divider(height: 1, indent: 16, endIndent: 16),
                  ListTile(
                    leading: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.red.shade50,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.logout_rounded,
                        color: Colors.red,
                        size: 20,
                      ),
                    ),
                    title: const Text(
                      'Đăng xuất',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: Colors.red,
                      ),
                    ),
                    onTap: () async {
                      final nav = Navigator.of(context, rootNavigator: true);
                      await authCtrl?.signOut();
                      try {
                        await FirebaseAuth.instance.signOut();
                      } catch (_) {}
                      if (!mounted) return;
                      nav.pushAndRemoveUntil(
                        MaterialPageRoute<void>(
                          builder: (_) => const AuthScreen(),
                        ),
                        (route) => false,
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryStatCard extends StatelessWidget {
  const _SummaryStatCard({
    required this.title,
    required this.value,
    required this.unit,
    required this.icon,
    required this.color,
  });

  final String title;
  final String value;
  final String unit;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: StepFlowTheme.border),
      ),
      child: Column(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(height: 6),
          Text(
            title,
            style: const TextStyle(
              fontSize: 11,
              color: StepFlowTheme.textSecondary,
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: StepFlowTheme.textPrimary,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            unit,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 10,
              color: StepFlowTheme.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Text(
            label,
            style: const TextStyle(
              color: StepFlowTheme.textSecondary,
              fontSize: 13,
            ),
          ),
          const Spacer(),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
