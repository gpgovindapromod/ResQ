import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/models/app_models.dart';
import '../../../core/services/app_state_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/resq_card.dart';

class ProfileHeader extends StatelessWidget {
  final AppStateService state;
  final ImagePicker? imagePicker;

  const ProfileHeader({
    super.key,
    required this.state,
    this.imagePicker,
  });

  static const List<String> _bloodGroups = [
    'O+',
    'O-',
    'A+',
    'A-',
    'B+',
    'B-',
    'AB+',
    'AB-',
    'Unknown',
  ];

  static String _roleDetailLabel(UserRole role, AppLocalizations loc) {
    return switch (role) {
      UserRole.volunteer => loc.tr('Volunteer Skills'),
      UserRole.ngoRelief => loc.tr('NGO / Relief Unit Name'),
      UserRole.authority => loc.tr('Authority Department / Jurisdiction'),
      UserRole.donor => loc.tr('Relief Contribution Focus'),
      UserRole.citizen => loc.tr('Special Assistance Note (Optional)'),
    };
  }

  /// Shared Edit Profile bottom sheet usable from header pencil icon and settings rows.
  static void showEditProfileModal(BuildContext context, AppStateService state) {
    final theme = Theme.of(context);
    final loc = AppLocalizations.of(context);
    final nameCtrl = TextEditingController(text: state.userName);
    final locationCtrl = TextEditingController(text: state.userLocation);
    final phoneCtrl = TextEditingController(text: state.userPhone);
    final emergencyCtrl = TextEditingController(text: state.emergencyContact);
    final roleDetailCtrl = TextEditingController(text: state.roleDetail);
    var selectedBloodGroup =
        _bloodGroups.contains(state.bloodGroup) ? state.bloodGroup : 'Unknown';

    showResqModalSheet<void>(
      context: context,
      includeKeyboardInsets: true,
      builder: (ctx) => StatefulBuilder(
        builder: (modalCtx, setModalState) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(loc.translate('edit_profile'), style: theme.textTheme.titleLarge),
                ),
                IconButton(
                  tooltip: loc.translate('close'),
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ],
            ),
            const SizedBox(height: AppTokens.s12),
            TextField(
              controller: nameCtrl,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: loc.translate('full_name'),
                prefixIcon: const Icon(Icons.person_outline_rounded),
              ),
            ),
            const SizedBox(height: AppTokens.s12),
            TextField(
              controller: locationCtrl,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: loc.tr('Area / District'),
                prefixIcon: const Icon(Icons.location_on_outlined),
              ),
            ),
            const SizedBox(height: AppTokens.s12),
            TextField(
              controller: phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                labelText: loc.tr('Mobile Number'),
                prefixIcon: const Icon(Icons.phone_outlined),
              ),
            ),
            const SizedBox(height: AppTokens.s12),
            TextField(
              controller: emergencyCtrl,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                labelText: loc.tr('Emergency Contact'),
                prefixIcon: const Icon(Icons.contact_phone_outlined),
              ),
            ),
            const SizedBox(height: AppTokens.s12),
            DropdownButtonFormField<String>(
              initialValue: selectedBloodGroup,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: loc.tr('Blood Group'),
                prefixIcon: const Icon(Icons.bloodtype_outlined),
              ),
              items: _bloodGroups
                  .map((bg) => DropdownMenuItem(value: bg, child: Text(bg)))
                  .toList(),
              onChanged: (val) {
                if (val != null) setModalState(() => selectedBloodGroup = val);
              },
            ),
            const SizedBox(height: AppTokens.s12),
            TextField(
              controller: roleDetailCtrl,
              decoration: InputDecoration(
                labelText: _roleDetailLabel(state.role, loc),
                prefixIcon: Icon(state.role.icon),
              ),
            ),
            const SizedBox(height: AppTokens.s24),
            FilledButton.icon(
              onPressed: () {
                state.updateProfile(
                  name: nameCtrl.text,
                  location: locationCtrl.text,
                  phone: phoneCtrl.text,
                  emergencyContact: emergencyCtrl.text,
                  bloodGroup: selectedBloodGroup,
                  roleDetail: roleDetailCtrl.text,
                );
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(loc.translate('profile_updated'))),
                );
              },
              icon: const Icon(Icons.check_rounded, size: 18),
              label: Text(loc.translate('save_changes')),
            ),
          ],
        ),
      ),
    ).whenComplete(() {
      nameCtrl.dispose();
      locationCtrl.dispose();
      phoneCtrl.dispose();
      emergencyCtrl.dispose();
      roleDetailCtrl.dispose();
    });
  }

  Future<void> _pickAndUploadAvatar(BuildContext context, ImageSource source) async {
    final loc = AppLocalizations.of(context);
    try {
      final picker = imagePicker ?? ImagePicker();
      final picked = await picker.pickImage(
        source: source,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 82,
      );
      if (picked == null) return;
      final cropped = await ImageCropper().cropImage(
        sourcePath: picked.path,
        aspectRatio: const CropAspectRatio(ratioX: 1, ratioY: 1),
        compressQuality: 85,
        uiSettings: [
          AndroidUiSettings(
            toolbarTitle: loc.tr('Crop Profile Photo'),
            toolbarColor: const Color(0xFF005C52),
            toolbarWidgetColor: Colors.white,
            lockAspectRatio: true,
          ),
          IOSUiSettings(
            title: loc.tr('Crop Profile Photo'),
            aspectRatioLockEnabled: true,
          ),
        ],
      );
      if (cropped == null) return;
      final cloudSynced = await state.updateProfilePicture(File(cropped.path));
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            cloudSynced
                ? loc.tr('Profile photo updated')
                : loc.tr('Profile photo saved locally on device'),
          ),
        ),
      );
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(loc.tr('Could not select photo right now'))),
      );
    }
  }

  void _openFullAvatarPreview(BuildContext context, File? localFile, String networkUrl) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final loc = AppLocalizations.of(context);
    showDialog<void>(
      context: context,
      useSafeArea: false,
      builder: (ctx) => Dialog.fullscreen(
        backgroundColor: cs.surface,
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppTokens.s16,
                  vertical: AppTokens.s8,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(state.userName, style: theme.textTheme.titleLarge),
                    ),
                    IconButton(
                      tooltip: loc.translate('close'),
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(AppTokens.s16),
                  child: InteractiveViewer(
                    minScale: 1.0,
                    maxScale: 4.0,
                    child: Center(
                      child: localFile != null
                          ? Image.file(localFile, fit: BoxFit.contain)
                          : Image.network(networkUrl, fit: BoxFit.contain),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showAvatarOptionsSheet(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final loc = AppLocalizations.of(context);
    final localFile = state.avatarPath.isNotEmpty && File(state.avatarPath).existsSync()
        ? File(state.avatarPath)
        : null;
    final hasAnyPhoto = localFile != null || state.avatarUrl.isNotEmpty;

    showResqModalSheet<void>(
      context: context,
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(loc.tr('Profile Photo'), style: theme.textTheme.titleLarge),
              ),
              IconButton(
                tooltip: loc.translate('close'),
                icon: const Icon(Icons.close_rounded),
                onPressed: () => Navigator.pop(ctx),
              ),
            ],
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: Text(loc.tr('Take Photo (Camera)')),
            onTap: () {
              Navigator.pop(ctx);
              _pickAndUploadAvatar(context, ImageSource.camera);
            },
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: Text(loc.tr('Choose from Gallery')),
            onTap: () {
              Navigator.pop(ctx);
              _pickAndUploadAvatar(context, ImageSource.gallery);
            },
          ),
          if (hasAnyPhoto)
            ListTile(
              leading: const Icon(Icons.zoom_in_rounded),
              title: Text(loc.tr('View Full Photo')),
              onTap: () {
                Navigator.pop(ctx);
                _openFullAvatarPreview(context, localFile, state.avatarUrl);
              },
            ),
          if (hasAnyPhoto)
            ListTile(
              leading: Icon(Icons.delete_outline_rounded, color: cs.error),
              title: Text(
                loc.tr('Remove Profile Photo'),
                style: theme.textTheme.bodyLarge?.copyWith(color: cs.error),
              ),
              onTap: () async {
                Navigator.pop(ctx);
                await state.removeProfilePicture();
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(loc.tr('Profile photo removed'))),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildAvatarWidget(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final c = context.resqColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final localFile = state.avatarPath.isNotEmpty && File(state.avatarPath).existsSync()
        ? File(state.avatarPath)
        : null;

    Widget avatarContent;
    if (localFile != null) {
      avatarContent = Image.file(
        localFile,
        width: 68,
        height: 68,
        cacheWidth: 256,
        fit: BoxFit.cover,
      );
    } else if (state.avatarUrl.isNotEmpty) {
      avatarContent = Image.network(
        state.avatarUrl,
        width: 68,
        height: 68,
        cacheWidth: 256,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => ResqSquircleIcon(
          icon: state.role.icon,
          size: 68,
          iconSize: 32,
          backgroundColor: isDark ? cs.primaryContainer : c.headerBg,
          foregroundColor: isDark ? cs.onPrimaryContainer : c.onHeader,
        ),
      );
    } else {
      avatarContent = ResqSquircleIcon(
        icon: state.role.icon,
        size: 68,
        iconSize: 32,
        backgroundColor: isDark ? cs.primaryContainer : c.headerBg,
        foregroundColor: isDark ? cs.onPrimaryContainer : c.onHeader,
      );
    }

    return Semantics(
      button: true,
      container: true,
      label: 'Change profile picture for ${state.userName}',
      child: InkWell(
        onTap: state.isUploadingAvatar ? null : () => _showAvatarOptionsSheet(context),
        borderRadius: AppTokens.borderRadiusMd,
        child: SizedBox(
          width: 72,
          height: 72,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              ClipRRect(
                borderRadius: AppTokens.borderRadiusMd,
                child: avatarContent,
              ),
              if (state.isUploadingAvatar)
                Positioned.fill(
                  child: Container(
                    decoration: BoxDecoration(
                      color: cs.scrim.withValues(alpha: 0.45),
                      borderRadius: AppTokens.borderRadiusMd,
                    ),
                    alignment: Alignment.center,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: cs.onPrimary,
                    ),
                  ),
                ),
              Positioned(
                right: 0,
                bottom: 0,
                child: Material(
                  color: cs.primary,
                  shape: RoundedRectangleBorder(
                    borderRadius: AppTokens.borderRadiusSm,
                    side: BorderSide(color: cs.surface, width: 1.5),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(AppTokens.s4),
                    child: Icon(
                      Icons.camera_alt_rounded,
                      size: 14,
                      color: cs.onPrimary,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final loc = AppLocalizations.of(context);

    return ResqCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildAvatarWidget(context),
              const SizedBox(width: AppTokens.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(state.userName, style: theme.textTheme.titleLarge),
                    if (state.userEmail.isNotEmpty) ...[
                      const SizedBox(height: AppTokens.s4),
                      Text(
                        state.userEmail,
                        style: theme.textTheme.bodySmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                    const SizedBox(height: AppTokens.s4),
                    Text(
                      state.roleDetail.isNotEmpty
                          ? '${state.userLocation} • ${state.roleDetail}'
                          : state.userLocation,
                      style: theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: AppTokens.s8),
                    Wrap(
                      spacing: AppTokens.s8,
                      runSpacing: AppTokens.s4,
                      children: [
                        Chip(
                          avatar: Icon(state.role.icon, size: 16, color: cs.onPrimaryContainer),
                          label: Text(state.role.label),
                          backgroundColor: cs.primaryContainer,
                          visualDensity: VisualDensity.compact,
                        ),
                        Chip(
                          label: Text(loc.translate('active_status')),
                          backgroundColor: context.resqColors.riskLowBg,
                          labelStyle: theme.textTheme.labelSmall?.copyWith(color: context.resqColors.riskLowText),
                          visualDensity: VisualDensity.compact,
                        ),
                        if (state.bloodGroup != 'Unknown')
                          Chip(
                            avatar: const Icon(Icons.bloodtype_outlined, size: 16),
                            label: Text(state.bloodGroup),
                            visualDensity: VisualDensity.compact,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: loc.translate('edit_profile'),
                icon: Icon(Icons.edit_outlined, color: cs.primary),
                onPressed: () => showEditProfileModal(context, state),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
