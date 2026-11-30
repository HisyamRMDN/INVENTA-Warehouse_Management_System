import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:warehouse_project/core/auth_role.dart';
import 'package:warehouse_project/core/supabase_config.dart';

class StaffManagementSheet extends StatefulWidget {
  const StaffManagementSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFFF4F6FA),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => DraggableScrollableSheet(
        initialChildSize: 0.82,
        minChildSize: 0.55,
        maxChildSize: 0.94,
        expand: false,
        builder: (_, __) => const StaffManagementSheet(),
      ),
    );
  }

  @override
  State<StaffManagementSheet> createState() => _StaffManagementSheetState();
}

class _StaffManagementSheetState extends State<StaffManagementSheet> {
  List _staffList = [];
  bool _loading = true;

  String get _currentUid => supabase.auth.currentUser?.id ?? '';

  @override
  void initState() {
    super.initState();
    _loadStaff();
  }

  Future<void> _loadStaff() async {
    setState(() => _loading = true);
    try {
      final rows = await supabase
          .from('profiles')
          .select('id, username, email, full_name, role, is_active, created_at')
          .order('created_at', ascending: true);
      if (!mounted) return;
      setState(() {
        _staffList = List.from(rows as List);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      _showSnack('Gagal memuat daftar staf: $e', isError: true);
    }
  }

  void _showSnack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor:
            isError ? Colors.red.shade700 : const Color(0xFF0F172A),
      ),
    );
  }

  Future<void> _toggleActive(Map<String, dynamic> staff, bool active) async {
    if (staff['id'] == _currentUid) {
      _showSnack('Tidak dapat menonaktifkan akun Anda sendiri', isError: true);
      return;
    }
    try {
      await supabase
          .from('profiles')
          .update({'is_active': active}).eq('id', staff['id']);
      await _loadStaff();
      _showSnack(active ? 'Akun staf diaktifkan' : 'Akun staf dinonaktifkan');
    } catch (e) {
      _showSnack('Gagal mengubah status: $e', isError: true);
    }
  }

  Future<void> _changeRole(Map<String, dynamic> staff, String newRole) async {
    if (staff['id'] == _currentUid && newRole != 'admin') {
      _showSnack('Tidak dapat menurunkan peran akun Anda sendiri',
          isError: true);
      return;
    }
    try {
      await supabase
          .from('profiles')
          .update({'role': newRole}).eq('id', staff['id']);
      await _loadStaff();
      _showSnack('Peran diperbarui ke ${newRole.toUpperCase()}');
    } catch (e) {
      _showSnack('Gagal mengubah peran: $e', isError: true);
    }
  }

  Future<void> _openCreateStaffDialog() async {
    final fullNameCtrl = TextEditingController();
    final usernameCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    String selectedRole = 'operator';
    bool submitting = false;
    String? errorMsg;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text(
            'Tambah Akun Staf',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (errorMsg != null) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEE2E2),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFFECACA)),
                    ),
                    child: Text(
                      errorMsg!,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFFB91C1C),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
                TextField(
                  controller: fullNameCtrl,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Nama Lengkap',
                    hintText: 'Contoh: Budi Santoso',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: usernameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Username Login',
                    hintText: 'Contoh: op.budi',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Email Staf',
                    hintText: 'budi@arasy39.com',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: passCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Password Awal (min. 6 karakter)',
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: selectedRole,
                  decoration: const InputDecoration(labelText: 'Peran Akses'),
                  items: const [
                    DropdownMenuItem(
                      value: 'operator',
                      child: Text('Operator Gudang (Mutasi & Opname)'),
                    ),
                    DropdownMenuItem(
                      value: 'admin',
                      child: Text('Admin (Akses Penuh)'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setDialogState(() => selectedRole = v);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: submitting ? null : () => Navigator.pop(ctx),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: submitting
                  ? null
                  : () async {
                      final username = usernameCtrl.text.trim().toLowerCase();
                      final email = emailCtrl.text.trim().toLowerCase();
                      final pass = passCtrl.text;
                      if (username.isEmpty ||
                          email.isEmpty ||
                          pass.length < 6) {
                        setDialogState(() {
                          errorMsg =
                              'Lengkapi username, email, dan password minimal 6 karakter';
                        });
                        return;
                      }
                      setDialogState(() {
                        submitting = true;
                        errorMsg = null;
                      });
                      try {
                        final res = await supabase.functions.invoke(
                          'manage-staff',
                          body: {
                            'action': 'create',
                            'full_name': fullNameCtrl.text.trim(),
                            'username': username,
                            'email': email,
                            'password': pass,
                            'role': selectedRole,
                          },
                        );
                        final data = res.data;
                        if (data is Map && data['error'] != null) {
                          throw Exception(data['error']);
                        }
                        if (!ctx.mounted) return;
                        Navigator.pop(ctx);
                        await _loadStaff();
                        _showSnack('Akun staf "$username" berhasil dibuat');
                      } on FunctionException catch (e) {
                        setDialogState(() {
                          submitting = false;
                          errorMsg =
                              'Server (${e.status}): ${e.details ?? e.reasonPhrase ?? 'Gagal memanggil fungsi'}';
                        });
                      } catch (e) {
                        setDialogState(() {
                          submitting = false;
                          errorMsg =
                              e.toString().replaceFirst('Exception: ', '');
                        });
                      }
                    },
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF1D4ED8),
              ),
              child: submitting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Simpan Staf'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openResetPasswordDialog(Map<String, dynamic> staff) async {
    final passCtrl = TextEditingController();
    bool submitting = false;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text(
            'Reset Password (${staff['username']})',
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
          ),
          content: TextField(
            controller: passCtrl,
            obscureText: true,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Password Baru (min. 6 karakter)',
            ),
          ),
          actions: [
            TextButton(
              onPressed: submitting ? null : () => Navigator.pop(ctx),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: submitting
                  ? null
                  : () async {
                      final newPass = passCtrl.text;
                      if (newPass.length < 6) {
                        _showSnack('Password minimal 6 karakter',
                            isError: true);
                        return;
                      }
                      setDialogState(() => submitting = true);
                      try {
                        final res = await supabase.functions.invoke(
                          'manage-staff',
                          body: {
                            'action': 'reset_password',
                            'user_id': staff['id'],
                            'new_password': newPass,
                          },
                        );
                        final data = res.data;
                        if (data is Map && data['error'] != null) {
                          throw Exception(data['error']);
                        }
                        if (!ctx.mounted) return;
                        Navigator.pop(ctx);
                        _showSnack('Password berhasil diperbarui');
                      } catch (e) {
                        setDialogState(() => submitting = false);
                        _showSnack('Gagal reset password: $e', isError: true);
                      }
                    },
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF0F172A),
              ),
              child: const Text('Perbarui'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Column(
        children: [
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: const Color(0xFFCBD5E1),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Kelola Staf Gudang',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    Text(
                      'Tambah operator, atur peran & akses akun',
                      style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                    ),
                  ],
                ),
              ),
              FilledButton.icon(
                onPressed: _openCreateStaffDialog,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF1D4ED8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.person_add_alt_1_rounded, size: 17),
                label: const Text('Tambah'),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _loadStaff,
                    child: ListView.separated(
                      itemCount: _staffList.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (_, idx) {
                        final s = _staffList[idx];
                        final role = UserRole.fromRaw(s['role'] as String?);
                        final isActive = s['is_active'] == true;
                        final isSelf = s['id'] == _currentUid;
                        final fullName = (s['full_name'] as String?)?.trim();
                        final username = (s['username'] as String?) ?? '-';
                        final email = (s['email'] as String?) ?? '';

                        return Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: isActive
                                  ? const Color(0xFFE2E8F0)
                                  : const Color(0xFFFECACA),
                            ),
                          ),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 20,
                                backgroundColor: role.isAdmin
                                    ? const Color(0xFFDBEAFE)
                                    : const Color(0xFFD1FAE5),
                                child: Icon(
                                  role.isAdmin
                                      ? Icons.admin_panel_settings_outlined
                                      : Icons.badge_outlined,
                                  size: 20,
                                  color: role.isAdmin
                                      ? const Color(0xFF1D4ED8)
                                      : const Color(0xFF047857),
                                ),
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
                                            (fullName != null &&
                                                    fullName.isNotEmpty)
                                                ? fullName
                                                : username,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 14,
                                              color: Color(0xFF0F172A),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 1.5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: role.isAdmin
                                                ? const Color(0xFFDBEAFE)
                                                : const Color(0xFFD1FAE5),
                                            borderRadius:
                                                BorderRadius.circular(6),
                                          ),
                                          child: Text(
                                            role.label.toUpperCase(),
                                            style: TextStyle(
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.w800,
                                              color: role.isAdmin
                                                  ? const Color(0xFF1D4ED8)
                                                  : const Color(0xFF047857),
                                            ),
                                          ),
                                        ),
                                        if (!isActive) ...[
                                          const SizedBox(width: 4),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 1.5,
                                            ),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFFEE2E2),
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: const Text(
                                              'NONAKTIF',
                                              style: TextStyle(
                                                fontSize: 9.5,
                                                fontWeight: FontWeight.w800,
                                                color: Color(0xFFDC2626),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '@$username${email.isNotEmpty ? ' • $email' : ''}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: Color(0xFF64748B),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (!isSelf)
                                PopupMenuButton<String>(
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  onSelected: (act) {
                                    switch (act) {
                                      case 'toggle_role':
                                        _changeRole(
                                          s,
                                          role.isAdmin ? 'operator' : 'admin',
                                        );
                                      case 'reset_pass':
                                        _openResetPasswordDialog(s);
                                      case 'toggle_active':
                                        _toggleActive(s, !isActive);
                                    }
                                  },
                                  itemBuilder: (_) => [
                                    PopupMenuItem(
                                      value: 'toggle_role',
                                      child: Text(
                                        role.isAdmin
                                            ? 'Jadikan Operator'
                                            : 'Jadikan Admin',
                                      ),
                                    ),
                                    const PopupMenuItem(
                                      value: 'reset_pass',
                                      child: Text('Reset Password'),
                                    ),
                                    PopupMenuItem(
                                      value: 'toggle_active',
                                      child: Text(
                                        isActive
                                            ? 'Nonaktifkan Akun'
                                            : 'Aktifkan Akun',
                                        style: TextStyle(
                                          color: isActive
                                              ? const Color(0xFFDC2626)
                                              : const Color(0xFF059669),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
