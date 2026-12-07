import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../database/app_database.dart';
import '../../domain/enums.dart';
import '../../l10n/app_localizations.dart';

/// Horizontal strip of photos attached to one record (a trip, an expense, a
/// fuel record). Photos are copied into app storage, so they survive the
/// gallery cache being cleared.
class AttachmentStrip extends ConsumerStatefulWidget {
  const AttachmentStrip({
    super.key,
    required this.ownerType,
    required this.ownerId,
    required this.kind,
    this.readOnly = false,
  });

  final AttachmentOwnerType ownerType;
  final String ownerId;
  final AttachmentKind kind;
  final bool readOnly;

  @override
  ConsumerState<AttachmentStrip> createState() => _AttachmentStripState();
}

class _AttachmentStripState extends ConsumerState<AttachmentStrip> {
  bool _busy = false;

  Future<void> _pick() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final picked = await FilePicker.pickFiles(type: FileType.image);
    final path = picked.isEmpty ? null : picked.single.path;
    if (path == null) return;
    setState(() => _busy = true);
    try {
      final service = await ref.read(attachmentServiceProvider.future);
      await service.importFile(
        ownerType: widget.ownerType,
        ownerId: widget.ownerId,
        kind: widget.kind,
        source: File(path),
      );
      messenger.showSnackBar(SnackBar(content: Text(l10n.t('photoAdded'))));
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.t('errorGeneric'))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open(Attachment attachment) async {
    final l10n = AppLocalizations.of(context);
    final service = await ref.read(attachmentServiceProvider.future);
    final file = await service.fileOf(attachment);
    if (!mounted) return;
    if (file == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l10n.t('attachmentMissing'))));
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        child: InteractiveViewer(
          maxScale: 4,
          child: Image.file(file, fit: BoxFit.contain),
        ),
      ),
    );
  }

  Future<void> _delete(Attachment attachment) async {
    final service = await ref.read(attachmentServiceProvider.future);
    await service.delete(attachment);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final repository = ref.watch(attachmentRepositoryProvider);
    return StreamBuilder<List<Attachment>>(
      stream: repository.watchFor(widget.ownerType, widget.ownerId),
      builder: (context, snapshot) {
        final rows = snapshot.data ?? const <Attachment>[];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  l10n.t('attachments'),
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const Spacer(),
                if (!widget.readOnly)
                  TextButton.icon(
                    onPressed: _busy ? null : _pick,
                    icon: const Icon(Icons.photo_camera_outlined, size: 18),
                    label: Text(l10n.t('addPhoto')),
                  ),
              ],
            ),
            if (rows.isEmpty)
              Text(
                l10n.t('noAttachments'),
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              )
            else
              SizedBox(
                height: 88,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: rows.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final attachment = rows[index];
                    return GestureDetector(
                      onTap: () => _open(attachment),
                      onLongPress: widget.readOnly
                          ? null
                          : () => _delete(attachment),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.file(
                          File(attachment.localPath),
                          width: 88,
                          height: 88,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stack) => Container(
                            width: 88,
                            height: 88,
                            color: Theme.of(context)
                                .colorScheme
                                .surfaceContainerHighest,
                            alignment: Alignment.center,
                            child: const Icon(
                              Icons.broken_image_outlined,
                              size: 20,
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        );
      },
    );
  }
}
