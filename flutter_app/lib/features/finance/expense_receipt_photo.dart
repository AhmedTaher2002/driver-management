import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/media/receipt_thumbnail.dart';
import '../../domain/enums.dart';
import '../../l10n/app_localizations.dart';

/// The expense's receipt: the photo on this phone when there is one, otherwise
/// the thumbnail that rode in with the row from the driver's phone. Tap opens it
/// full screen, pinch to zoom.
///
/// The second case is the whole point of the thumbnail: on a deployment with no
/// photo bucket the owner's phone still shows the receipt, because the small
/// JPEG travels inside the expense row itself.
class ExpenseReceiptPhoto extends ConsumerWidget {
  const ExpenseReceiptPhoto({
    super.key,
    required this.expenseId,
    this.thumbnail,
    this.size = 48,
  });

  final String expenseId;

  /// The base64 JPEG stored on the expense row, if the driver's phone made one.
  final String? thumbnail;

  /// Edge of the square in the row. The full-size view is unaffected.
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return FutureBuilder(
      future: ref
          .read(attachmentRepositoryProvider)
          .listFor(AttachmentOwnerType.expense, expenseId),
      builder: (context, snapshot) {
        final photos = snapshot.data ?? const [];
        final file = photos.isEmpty ? null : File(photos.first.localPath);
        final inline = file == null ? ReceiptThumbnail.decode(thumbnail) : null;
        if (file == null && inline == null) {
          return SizedBox(
            width: size,
            child: Text(
              l10n.t('noPhoto'),
              style: const TextStyle(fontSize: 9),
            ),
          );
        }

        final Widget full = file != null
            ? Image.file(file)
            : Image.memory(inline!, gaplessPlayback: true);
        final Widget small = file != null
            ? Image.file(
                file,
                width: size,
                height: size,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stack) => _BrokenPhoto(size: size),
              )
            : Image.memory(
                inline!,
                width: size,
                height: size,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                errorBuilder: (context, error, stack) => _BrokenPhoto(size: size),
              );

        return InkWell(
          onTap: () => showDialog<void>(
            context: context,
            builder: (context) => Dialog(
              backgroundColor: Colors.black,
              insetPadding: const EdgeInsets.all(12),
              child: Stack(
                children: [
                  InteractiveViewer(maxScale: 5, child: Center(child: full)),
                  Positioned(
                    top: 4,
                    right: 4,
                    child: IconButton(
                      icon: const Icon(Icons.close, color: Colors.white),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ),
                ],
              ),
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: small,
          ),
        );
      },
    );
  }
}

/// A thumbnail that will not decode still has to keep the row's height.
class _BrokenPhoto extends StatelessWidget {
  const _BrokenPhoto({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: const Icon(Icons.broken_image, size: 18),
    );
  }
}
