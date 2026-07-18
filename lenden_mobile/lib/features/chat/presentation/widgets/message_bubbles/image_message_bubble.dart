import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../../shared/models/chat_message_model.dart';
import '../../../../auth/presentation/providers/auth_provider.dart';
import '../../../domain/services/media_download_service.dart';
import '../../../../../core/config/supabase_config.dart';

/// Image message bubble (photo sharing only)
class ImageMessageBubble extends ConsumerWidget {
  final ChatMessageModel message;
  final bool isMe;

  const ImageMessageBubble({
    super.key,
    required this.message,
    required this.isMe,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(authStateProvider).user;
    final metadata = message.metadata ?? {};
    final imageUrl = metadata['imagekit_url'] as String?;
    final caption = metadata['caption'] as String? ?? message.content;
    final isUploading = metadata['uploading'] == true;
    final isFailed = metadata['failed'] == true;

    // Prefer immediate local preview (optimistic bubble)
    String? localPath = metadata['local_path'] as String?;

    // Fallback: show local file if downloaded_by contains local_path for current user
    if ((localPath == null || localPath.isEmpty) && me != null) {
      final downloadedBy = metadata['downloaded_by'];
      if (downloadedBy is Map<String, dynamic>) {
        final entry = downloadedBy[me.id];
        if (entry is Map<String, dynamic>) {
          localPath = entry['local_path'] as String?;
        }
      }
    }

    if ((imageUrl == null || imageUrl.isEmpty) &&
        (localPath == null || localPath.isEmpty || !File(localPath).existsSync())) {
      return _fallbackBubble(context, 'Image unavailable');
    }

    final hasLocal = localPath != null && localPath.isNotEmpty && File(localPath).existsSync();
    final hasRemote = imageUrl != null && imageUrl.isNotEmpty;

    final imageWidget = hasLocal
        ? Image.file(
            File(localPath),
            fit: BoxFit.cover,
          )
        : CachedNetworkImage(
            imageUrl: imageUrl!,
            fit: BoxFit.cover,
            placeholder: (context, _) => Container(
              color: Colors.grey.shade200,
              height: 220,
              child: const Center(child: CircularProgressIndicator()),
            ),
            errorWidget: (context, _, __) => Container(
              color: Colors.grey.shade200,
              height: 220,
              child: const Center(child: Icon(Icons.broken_image)),
            ),
          );

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.72,
        ),
        decoration: BoxDecoration(
          color: isMe ? const Color(0xFFDCF8C6) : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.grey.shade300),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: hasLocal
              ? () => _openLocalPreview(context, localPath!)
              : (hasRemote ? () => _openPreview(context, ref, imageUrl) : null),
          onLongPress: hasRemote ? () => _showActions(context, ref, imageUrl) : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
                child: SizedBox(
                  height: 220,
                  width: double.infinity,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      imageWidget,
                      if (isUploading)
                        Container(
                          color: Colors.black.withValues(alpha: 0.35),
                          child: const Center(
                            child: SizedBox(
                              width: 28,
                              height: 28,
                              child: CircularProgressIndicator(
                                strokeWidth: 3,
                                valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                              ),
                            ),
                          ),
                        ),
                      if (isFailed)
                        Positioned(
                          top: 10,
                          right: 10,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.red.withValues(alpha: 0.85),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Text(
                              'Failed',
                              style: TextStyle(color: Colors.white, fontSize: 11),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (caption != null && caption.trim().isNotEmpty)
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: Text(caption.trim()),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text(
                      TimeOfDay.fromDateTime(message.createdAt).format(context),
                      style: TextStyle(fontSize: 11, color: Colors.grey[600]),
                    ),
                    if (isMe && !isUploading) ...[
                      const SizedBox(width: 6),
                      Text(
                        message.statusIcon,
                        style: TextStyle(
                          fontSize: 12,
                          color: message.isReadStatus ? Colors.blue : Colors.grey[700],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _fallbackBubble(BuildContext context, String text) {
    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isMe ? const Color(0xFFDCF8C6) : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.grey.shade300),
        ),
        child: Text(text),
      ),
    );
  }

  Future<void> _openPreview(BuildContext context, WidgetRef ref, String url) async {
    await showDialog<void>(
      context: context,
      builder: (_) => Dialog(
        insetPadding: const EdgeInsets.all(12),
        child: Stack(
          children: [
            InteractiveViewer(
              child: CachedNetworkImage(
                imageUrl: url,
                fit: BoxFit.contain,
                placeholder: (context, _) => const SizedBox(
                  height: 280,
                  child: Center(child: CircularProgressIndicator()),
                ),
                errorWidget: (context, _, __) =>
                    const SizedBox(height: 280, child: Center(child: Icon(Icons.broken_image))),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openLocalPreview(BuildContext context, String localPath) async {
    await showDialog<void>(
      context: context,
      builder: (_) => Dialog(
        insetPadding: const EdgeInsets.all(12),
        child: Stack(
          children: [
            InteractiveViewer(
              child: Image.file(
                File(localPath),
                fit: BoxFit.contain,
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showActions(BuildContext context, WidgetRef ref, String url) {
    showModalBottomSheet(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.download),
              title: const Text('Save to device'),
              onTap: () async {
                Navigator.pop(context);
                final me = ref.read(authStateProvider).user;
                if (me == null) return;
                try {
                  final downloader = MediaDownloadService(supabase);
                  await downloader.downloadMedia(
                    messageId: message.id,
                    imagekitUrl: url,
                    fileType: 'image',
                    userId: me.id,
                  );
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Saved to device')),
                    );
                  }
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Failed to save: $e'), backgroundColor: Colors.red),
                    );
                  }
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}

