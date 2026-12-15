import 'dart:io';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:motocare/data/models/message_model.dart';
import 'package:motocare/data/repositories/message_repository.dart';
import 'package:motocare/services/chat_attachment_storage_service.dart';
import 'package:motocare/services/supabase_service.dart';
import 'package:motocare/utils/formatters.dart';

/// Layar chat antara User dan Owner bengkel dalam satu [conversationId].
///
/// Pesan diimpor/ekspor via `MessageRepository` (Supabase `messages`).
/// Lampiran foto diupload ke bucket `chat-attachments` dengan path
/// `{senderId}/{conversationId}/{fileName}` dan signed URL dibuat hanya setelah
/// relasi peserta percakapan terverifikasi (ISSUE-04).
class ChatScreen extends StatefulWidget {
  final String conversationId;
  final String currentUserId;
  final String title;
  final String? peerName;
  final String? peerSubtitle;
  final bool isOwnerView;
  final List<MessageModel>? initialMessagesForTest;
  final bool skipInitialFetch;

  const ChatScreen({
    super.key,
    required this.conversationId,
    required this.currentUserId,
    this.title = 'Chat',
    this.peerName,
    this.peerSubtitle,
    this.isOwnerView = false,
    this.initialMessagesForTest,
    this.skipInitialFetch = false,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final MessageRepository _messageRepo = MessageRepository();
  final ChatAttachmentStorageService _attachmentService =
      ChatAttachmentStorageService();
  final ImagePicker _imagePicker = ImagePicker();
  final Map<String, Future<String?>> _signedUrlCache = {};

  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  List<MessageModel> _messages = const <MessageModel>[];
  bool _loading = true;
  bool _sending = false;
  String? _error;
  StreamSubscription<List<Map<String, dynamic>>>? _reconnectSub;

  String get _effectiveUserId =>
      (!widget.skipInitialFetch
          ? SupabaseService.instance?.client.auth.currentUser?.id
          : null) ??
      widget.currentUserId;

  @override
  void initState() {
    super.initState();
    if (widget.initialMessagesForTest != null) {
      _messages = widget.initialMessagesForTest!;
      _loading = false;
    }
    if (!widget.skipInitialFetch) {
      _loadMessages();
      _subscribeRealtime();
    } else {
      _loading = false;
    }
  }

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    _reconnectSub?.cancel();
    super.dispose();
  }

  bool _isOwn(MessageModel message) {
    final sender = message.senderId.trim().toLowerCase();
    final current = _effectiveUserId.trim().toLowerCase();
    return sender.isNotEmpty && sender == current;
  }

  /// Subscribe Realtime untuk tabel `messages` di percakapan ini.
  /// Offline (client null) → stream null, tidak ada langganan.
  void _subscribeRealtime() {
    final stream = _messageRepo.streamForConversation(widget.conversationId);
    if (stream == null) return;
    _reconnectSub = stream.listen(
      (rows) {
        final updated = MessageModel.mergeRealtimeRows(
          existing: _messages,
          incomingRows: rows,
        );
        if (!mounted) return;
        setState(() => _messages = updated);
        _scrollToBottom();
      },
      onError: (Object error, StackTrace st) {
        debugPrint('[MotoCare] Chat realtime unavailable: $error');
      },
    );
  }

  Future<void> _loadMessages({bool showSpinner = false}) async {
    if (showSpinner || _messages.isEmpty) {
      setState(() {
        _loading = true;
        _error = null;
      });
    } else {
      setState(() => _error = null);
    }
    try {
      final messages = await _messageRepo.listForConversation(
        widget.conversationId,
      );
      if (!mounted) return;
      setState(() {
        _messages = messages;
        _loading = false;
      });
      _scrollToBottom();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Gagal memuat pesan: $e';
        _loading = false;
      });
    }
  }

  Future<void> _scrollToBottom() async {
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scrollController.hasClients) {
        _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
      }
    });
  }

  Future<void> _send() async {
    final text = _messageController.text.trim();
    if (text.isEmpty) return;

    setState(() {
      _sending = true;
      _error = null;
    });

    try {
      final sent = await _messageRepo.send(
        conversationId: widget.conversationId,
        senderId: _effectiveUserId,
        message: text,
      );
      _messageController.clear();
      if (mounted && !_messages.any((m) => m.id == sent.id)) {
        setState(() {
          _messages = [..._messages, sent];
          _loading = false;
        });
      }
      await _loadMessages();
      await _scrollToBottom();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Gagal mengirim: $e');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<String?> _getAttachmentUrl(String path) {
    return _signedUrlCache.putIfAbsent(path, () async {
      final trimmed = path.trim();
      if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
        return trimmed;
      }
      try {
        return await _attachmentService.signedUrl(
          path: trimmed,
          requesterId: _effectiveUserId,
          relationVerified: true,
        );
      } catch (e) {
        debugPrint('[MotoCare] Chat attachment signedUrl failed: $e');
        return null;
      }
    });
  }

  void _openFullScreenImage(String imageUrl) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(12),
        child: Stack(
          children: [
            InteractiveViewer(
              child: Center(
                child: Image.network(
                  imageUrl,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'Gagal memuat gambar',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: IconButton(
                icon: const Icon(Icons.close, color: Colors.white),
                onPressed: () => Navigator.of(ctx).pop(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickAndSendAttachment() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt),
              title: const Text('Ambil Foto dari Kamera'),
              onTap: () => Navigator.of(ctx).pop(ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: const Text('Pilih dari Galeri'),
              onTap: () => Navigator.of(ctx).pop(ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;

    final picked = await _imagePicker.pickImage(
      source: source,
      imageQuality: 80,
      maxWidth: 1600,
    );
    if (picked == null) return;

    setState(() {
      _sending = true;
      _error = null;
    });

    try {
      final bytes = await File(picked.path).readAsBytes();
      final rawExt = p.extension(picked.path).trim().toLowerCase();
      final ext = (rawExt.isNotEmpty && rawExt.length <= 5) ? rawExt : '.jpg';
      final fileName = 'chat-${DateTime.now().millisecondsSinceEpoch}$ext';

      final storedPath = await _attachmentService.upload(
        senderId: _effectiveUserId,
        conversationId: widget.conversationId,
        fileName: fileName,
        fileBytes: bytes,
      );

      await _messageRepo.send(
        conversationId: widget.conversationId,
        senderId: _effectiveUserId,
        message: 'Lampiran foto',
        attachmentUrl: storedPath,
      );
      _messageController.clear();
      await _loadMessages();
      await _scrollToBottom();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Gagal mengirim lampiran: $e');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Widget _buildAttachmentPreview(String attachmentPath, {required bool isOwn}) {
    final fileName = attachmentPath.split('/').last;
    return FutureBuilder<String?>(
      future: _getAttachmentUrl(attachmentPath),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Container(
            width: 210,
            height: 140,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: isOwn ? Colors.white12 : Colors.grey.shade200,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          );
        }
        final url = snapshot.data;
        if (url == null || url.isEmpty) {
          return Text(
            'Lampiran: $fileName',
            style: TextStyle(
              fontSize: 11,
              color: isOwn ? Colors.white70 : Colors.grey.shade700,
            ),
          );
        }
        return GestureDetector(
          onTap: () => _openFullScreenImage(url),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Image.network(
              url,
              width: 210,
              height: 160,
              fit: BoxFit.cover,
              loadingBuilder: (context, child, progress) {
                if (progress == null) return child;
                return Container(
                  width: 210,
                  height: 160,
                  alignment: Alignment.center,
                  color: isOwn ? Colors.white12 : Colors.grey.shade200,
                  child: const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                );
              },
              errorBuilder: (_, _, _) => Container(
                width: 210,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: isOwn ? Colors.white12 : Colors.grey.shade200,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'Lampiran: $fileName',
                  style: TextStyle(
                    fontSize: 11,
                    color: isOwn ? Colors.white70 : Colors.grey.shade700,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildMessage(MessageModel message) {
    final isOwn = _isOwn(message);
    final maxBubbleWidth = MediaQuery.of(context).size.width * 0.75;
    final senderLabel = widget.peerName?.trim().isNotEmpty == true
        ? widget.peerName!.trim()
        : (widget.isOwnerView ? 'Pelanggan' : 'Bengkel');
    final timeStr = Formatters.formatTime(message.createdAt);

    return Align(
      key: ValueKey('chat-bubble-${message.id}'),
      alignment: isOwn ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxBubbleWidth),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 12),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: isOwn ? const Color(0xFF1E3A8A) : Colors.white,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(16),
              topRight: const Radius.circular(16),
              bottomLeft: Radius.circular(isOwn ? 16 : 4),
              bottomRight: Radius.circular(isOwn ? 4 : 16),
            ),
            border: isOwn
                ? null
                : Border.all(color: Colors.grey.shade300),
          ),
          child: Column(
            crossAxisAlignment:
                isOwn ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            children: [
              if (!isOwn)
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Text(
                    senderLabel,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF1E3A8A),
                    ),
                  ),
                ),
              if (message.attachmentUrl != null) ...[
                _buildAttachmentPreview(message.attachmentUrl!, isOwn: isOwn),
                if (message.message.trim().isNotEmpty &&
                    message.message.trim() != 'Lampiran foto')
                  const SizedBox(height: 6),
              ],
              if (message.attachmentUrl == null ||
                  (message.message.trim().isNotEmpty &&
                      message.message.trim() != 'Lampiran foto'))
                Text(
                  message.message,
                  style: TextStyle(
                    color: isOwn ? Colors.white : Colors.black87,
                    fontSize: 14,
                  ),
                ),
              if (timeStr.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  timeStr,
                  style: TextStyle(
                    fontSize: 10,
                    color: isOwn ? Colors.white70 : Colors.grey.shade600,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appBarTitle = widget.peerName?.trim().isNotEmpty == true
        ? widget.peerName!.trim()
        : widget.title;
    final hasSubtitle = widget.peerSubtitle != null &&
        widget.peerSubtitle!.trim().isNotEmpty;

    return Scaffold(
      backgroundColor: const Color(0xFFF1F5F9),
      appBar: AppBar(
        title: hasSubtitle
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(appBarTitle, style: const TextStyle(fontSize: 17)),
                  Text(
                    widget.peerSubtitle!.trim(),
                    style: const TextStyle(
                      fontSize: 12,
                      color: Colors.white70,
                      fontWeight: FontWeight.normal,
                    ),
                  ),
                ],
              )
            : Text(appBarTitle),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loading ? null : _loadMessages,
            tooltip: 'Muat ulang pesan',
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null && _messages.isEmpty
                ? Center(
                    child: Text(
                      _error!,
                      style: const TextStyle(color: Colors.red),
                    ),
                  )
                : _messages.isEmpty
                ? const Center(
                    child: Text(
                      'Belum ada pesan',
                      style: TextStyle(color: Colors.grey),
                    ),
                  )
                : ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    reverse: false,
                    itemCount: _messages.length,
                    itemBuilder: (context, index) =>
                        _buildMessage(_messages[index]),
                  ),
          ),
          if (_error != null && _messages.isNotEmpty)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                _error!,
                style: const TextStyle(color: Colors.red, fontSize: 12),
              ),
            ),
          Container(
            color: Colors.white,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.attach_file),
                      onPressed: _sending ? null : _pickAndSendAttachment,
                      tooltip: 'Lampiran',
                    ),
                    Expanded(
                      child: TextField(
                        controller: _messageController,
                        enabled: !_sending,
                        decoration: const InputDecoration(
                          hintText: 'Ketik pesan...',
                          border: OutlineInputBorder(),
                          contentPadding: EdgeInsets.symmetric(horizontal: 12),
                        ),
                        onSubmitted: (_) => _send(),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.send),
                      onPressed: _sending ? null : _send,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
