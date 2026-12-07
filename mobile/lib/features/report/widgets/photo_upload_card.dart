import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/resq_card.dart';

class PhotoUploadCard extends StatelessWidget {
  final File? imageFile;
  final ValueChanged<ImageSource> onPickImage;
  final VoidCallback onClearImage;

  const PhotoUploadCard({
    super.key,
    required this.imageFile,
    required this.onPickImage,
    required this.onClearImage,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final loc = AppLocalizations.of(context);

    return ResqCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(loc.translate('attach_photo'), style: theme.textTheme.titleSmall),
          const SizedBox(height: AppTokens.s12),
          if (imageFile != null)
            Stack(
              children: [
                Semantics(
                  image: true,
                  label: 'Attached incident photo',
                  child: ClipRRect(
                    borderRadius: AppTokens.borderRadiusSm,
                    child: Image.file(
                      imageFile!,
                      fit: BoxFit.cover,
                      width: double.infinity,
                      height: 150,
                    ),
                  ),
                ),
                Positioned(
                  top: AppTokens.s8,
                  right: AppTokens.s8,
                  child: IconButton.filledTonal(
                    tooltip: 'Remove photo',
                    onPressed: onClearImage,
                    icon: const Icon(Icons.close_rounded),
                  ),
                ),
              ],
            )
          else
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppTokens.s16),
              decoration: BoxDecoration(
                color: cs.surface,
                borderRadius: AppTokens.borderRadiusSm,
                border: Border.all(color: cs.outline),
              ),
              child: Column(
                children: [
                  Icon(Icons.add_a_photo_outlined, size: 28, color: cs.primary),
                  const SizedBox(height: AppTokens.s8),
                  Text(
                    loc.translate('tap_upload_photo'),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: AppTokens.s12),
                  Wrap(
                    spacing: AppTokens.s8,
                    runSpacing: AppTokens.s8,
                    alignment: WrapAlignment.center,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => onPickImage(ImageSource.camera),
                        icon: const Icon(Icons.photo_camera_outlined, size: 18),
                        label: const Text('Camera'),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: () => onPickImage(ImageSource.gallery),
                        icon: const Icon(Icons.photo_library_outlined, size: 18),
                        label: const Text('Gallery'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
