import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/services/haptic_service.dart';
import '../../core/theme/app_theme.dart';

class PatientAvatar extends StatelessWidget {
  const PatientAvatar({
    super.key,
    required this.gender,
    required this.dateOfBirth,
    this.customPhotoPath = '',
    this.size = 70,
    this.showEditBadge = true,
    this.onEdit,
    this.darkSurface = false,
  });

  final String gender;
  final String dateOfBirth;
  final String customPhotoPath;
  final double size;
  final bool showEditBadge;
  final VoidCallback? onEdit;
  final bool darkSurface;

  @override
  Widget build(BuildContext context) {
    final avatarGender = _AvatarGender.from(gender);
    final photoPath = customPhotoPath.trim();
    final badgeSize = (size * 0.32).clamp(18.0, 26.0);

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: darkSurface
                      ? Colors.white.withValues(alpha: 0.70)
                      : Colors.white,
                  width: size >= 66 ? 3 : 2,
                ),
                boxShadow: AppShadows.colored(
                  AppColors.brand,
                  alpha: darkSurface ? 0.14 : 0.18,
                ),
              ),
              child: ClipOval(
                child: photoPath.isEmpty
                    ? _DefaultAvatarImage(gender: avatarGender)
                    : Image.file(
                        File(photoPath),
                        fit: BoxFit.cover,
                        filterQuality: FilterQuality.medium,
                        errorBuilder: (_, _, _) =>
                            _DefaultAvatarImage(gender: avatarGender),
                      ),
              ),
            ),
          ),
          if (showEditBadge)
            Positioned(
              right: -1,
              bottom: size * 0.05,
              child: Material(
                color: Colors.transparent,
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: onEdit == null
                      ? null
                      : () {
                          AppHaptics.selection();
                          onEdit!();
                        },
                  child: Container(
                    width: badgeSize,
                    height: badgeSize,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AppColors.brand.withValues(alpha: 0.14),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.brandDeep.withValues(alpha: 0.10),
                          blurRadius: 10,
                          offset: const Offset(0, 5),
                        ),
                      ],
                    ),
                    child: Icon(
                      Icons.edit_rounded,
                      color: AppColors.brand,
                      size: badgeSize * 0.55,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _DefaultAvatarImage extends StatelessWidget {
  const _DefaultAvatarImage({required this.gender});

  final _AvatarGender gender;

  @override
  Widget build(BuildContext context) => Image.asset(
    gender.assetPath,
    fit: BoxFit.cover,
    filterQuality: FilterQuality.medium,
  );
}

enum _AvatarGender {
  male,
  female;

  String get assetPath => switch (this) {
    _AvatarGender.male => 'assets/avatars/male_default_avatar.png',
    _AvatarGender.female => 'assets/avatars/female_default_avatar.png',
  };

  static _AvatarGender from(String value) {
    final normalized = value.trim().toLowerCase();
    if (normalized == 'female' || normalized == 'girl') {
      return _AvatarGender.female;
    }
    return _AvatarGender.male;
  }
}
