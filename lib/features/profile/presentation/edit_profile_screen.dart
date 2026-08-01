import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:ortam_app/core/router/app_routes.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';
import 'package:ortam_app/core/widgets/info_banner.dart';
import 'package:ortam_app/core/widgets/primary_action_button.dart';
import 'package:ortam_app/features/profile/data/local_profile_store.dart';
import 'package:ortam_app/features/profile/data/profile_avatar_service.dart';
import 'package:ortam_app/features/profile/domain/user_profile_data.dart';
import 'package:ortam_app/features/profile/presentation/profile_avatar.dart';
import 'package:ortam_app/features/profile/presentation/profile_links_editor.dart';
import 'package:ortam_app/features/profile/presentation/profile_photos_editor.dart';
import 'package:ortam_app/features/taste/presentation/external_accounts_editor.dart';

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _bioController = TextEditingController();
  final _linksEditorKey = GlobalKey<ProfileLinksEditorState>();
  final _externalAccountsKey = GlobalKey<ExternalAccountsEditorState>();
  UserProfileData _original = UserProfileData.defaults;
  bool _isLoading = true;
  bool _isSaving = false;
  bool _isUploadingAvatar = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final profile = await LocalProfileStore.load();
    if (!mounted) return;
    _nameController.text = profile.displayName;
    _bioController.text = profile.bio;
    setState(() {
      _original = profile;
      _isLoading = false;
    });
  }

  Future<void> _openInterests() async {
    await context.push(AppRoutes.preferences);
    final profile = await LocalProfileStore.load();
    if (!mounted) return;
    setState(() => _original = profile);
  }

  Future<void> _pickAvatar() async {
    if (_isUploadingAvatar || _isSaving) return;
    setState(() => _isUploadingAvatar = true);
    try {
      final result = await ProfileAvatarService.pickAndSave();
      if (result == null || !mounted) return;
      final updated = _original.copyWith(avatarUrl: result.avatarUrl);
      await LocalProfileStore.save(updated);
      if (!mounted) return;
      setState(() => _original = updated);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profil fotoğrafı güncellendi.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Fotoğraf yüklenemedi: $error')),
      );
    } finally {
      if (mounted) setState(() => _isUploadingAvatar = false);
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_isSaving || !_formKey.currentState!.validate()) return;
    setState(() => _isSaving = true);

    final profile = _original.copyWith(
      displayName: _nameController.text.trim(),
      bio: _bioController.text.trim(),
    );

    try {
      await LocalProfileStore.save(profile);
      await _linksEditorKey.currentState?.save();
      await _externalAccountsKey.currentState?.save();
      final readBack = await LocalProfileStore.load();
      if (!mounted) return;
      if (readBack.displayName != profile.displayName ||
          readBack.bio != profile.bio) {
        throw StateError('Profil doğrulaması başarısız.');
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Profil değişiklikleri kalıcı olarak kaydedildi.'),
        ),
      );
      context.pop(true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profil kaydedilemedi. Tekrar dene.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: const Text('Profili düzenle'),
      ),
      body: SafeArea(
        top: false,
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : Form(
                key: _formKey,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 32),
                  children: [
                    Center(
                      child: Stack(
                        children: [
                          ProfileAvatar(
                            avatarUrl: _original.avatarUrl,
                            size: 92,
                            borderColor: OrtamColors.brand,
                          ),
                          Positioned(
                            right: 1,
                            bottom: 1,
                            child: Material(
                              color: OrtamColors.brand,
                              shape: const CircleBorder(),
                              elevation: 2,
                              child: InkWell(
                                customBorder: const CircleBorder(),
                                onTap: _isUploadingAvatar ? null : _pickAvatar,
                                child: SizedBox(
                                  width: 32,
                                  height: 32,
                                  child: Icon(
                                    _isUploadingAvatar
                                        ? Icons.hourglass_top_rounded
                                        : Icons.edit_rounded,
                                    size: 17,
                                    color: Colors.black,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                    ProfilePhotosEditor(enabled: !_isSaving),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _nameController,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(labelText: 'Adın'),
                      validator: (value) {
                        final length = value?.trim().length ?? 0;
                        if (length < 2) {
                          return 'Adın en az 2 karakter olmalı.';
                        }
                        if (length > 32) {
                          return 'Adın en fazla 32 karakter olabilir.';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _bioController,
                      maxLines: 4,
                      maxLength: 160,
                      decoration: const InputDecoration(
                        labelText: 'Biyografi',
                        alignLabelWithHint: true,
                      ),
                    ),
                    const SizedBox(height: 10),
                    const InfoBanner(
                      message:
                          'Hobiler ve ilgi alanları artık Tanışma Tercihleri altında tek merkezden yönetilir.',
                      color: OrtamColors.duo,
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: _isSaving ? null : _openInterests,
                      icon: const Icon(Icons.interests_outlined),
                      label: Text(
                        _original.interests.isEmpty
                            ? 'Hobileri düzenle'
                            : 'Hobileri düzenle (${_original.interests.length})',
                      ),
                    ),
                    const SizedBox(height: 16),
                    ExternalAccountsEditor(
                      key: _externalAccountsKey,
                      enabled: !_isSaving,
                    ),
                    const SizedBox(height: 16),
                    ProfileLinksEditor(
                      key: _linksEditorKey,
                      enabled: !_isSaving,
                    ),
                    const SizedBox(height: 24),
                    PrimaryActionButton(
                      label: _isSaving
                          ? 'Kaydediliyor...'
                          : 'Değişiklikleri kaydet',
                      icon: _isSaving
                          ? Icons.hourglass_top_rounded
                          : Icons.save_outlined,
                      onPressed: _isSaving ? null : _save,
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}
