import 'dart:io';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:motocare/data/models/message_model.dart';
import 'package:motocare/data/repositories/message_repository.dart';
import 'package:motocare/services/chat_attachment_storage_service.dart';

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

  const ChatScreen({
    super.key,
    required this.conversationId,
    required this.currentUserId,
    this.title = 'Chat',
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final MessageRepository _messageRepo = MessageRepository();
  final ChatAttachmentStorageService _attachmentService =
      ChatAttachmentStorageService();

  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  List<MessageModel> _messages = const <MessageModel>[];
  bool _loading = true;
  bool _sending = false;
  String? _error;
  StreamSubscription<List<Map<String, dynamic>>>? _reconnectSub;

  @override
  void initState() {
    super.initState();
    _loadMessages();
    _subscribeRealtime();
  }

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    _reconnectSub?.cancel();
    super.dispose();
  }

  /// Subscribe Realtime untuk tabel `messages` di percakapan ini.
  /// Offline (client null) → stream null, tidak ada langganan.
  void _subscribeRealtime() {
    final stream = _messageRepo.streamForConversation(widget.conversationId);
    if (stream == null) return;
    _reconnectSub = stream.listen((rows) {
      final updated = MessageModel.mergeRealtimeRows(
        existing: _messages,
        incomingRows: rows,
      );
      if (!mounted) return;
      setState(() => _messages = updated);
    });
  }

  Future<void> _loadMessages() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final messages = await _messageRepo.listForConversation(
        widget.conversationId,
      );
      if (!mounted) return;
      setState(() => _messages = messages);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Gagal memuat pesan: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _scrollToBottom() async {
    await Future.delayed(const Duration(milliseconds: 100));
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
    }
  }

  Future<void> _send() async {
    final text = _messageController.text.trim();
    if (text.isEmpty) return;

    setState(() {
      _sending = true;
      _error = null;
    });

    try {
      await _messageRepo.send(
        conversationId: widget.conversationId,
        senderId: widget.currentUserId,
        message: text,
      );
      _messageController.clear();
      await _loadMessages();
      await _scrollToBottom();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Gagal mengirim: $e');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _pickAndSendAttachment() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.image,
      dialogTitle: 'Pilih lampiran chat',
    );
    final path = result?.files.singleOrNull?.path;
    if (path == null) return;

    final bytes = await File(path).readAsBytes();
    final fileName =
        'chat-${DateTime.now().millisecondsSinceEpoch}.${path.split('.').last}';

    try {
      final storedPath = await _attachmentService.upload(
        senderId: widget.currentUserId,
        conversationId: widget.conversationId,
        fileName: fileName,
        fileBytes: bytes,
      );

      await _messageRepo.send(
        conversationId: widget.conversationId,
        senderId: widget.currentUserId,
        message: 'Lampiran foto',
        attachmentUrl: storedPath,
      );
      _messageController.clear();
      await _loadMessages();
      await _scrollToBottom();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Gagal mengirim lampiran: $e');
    }
  }

  Widget _buildMessage(MessageModel message) {
    final isOwn = message.isOwnMessage(widget.currentUserId);
    return Row(
      mainAxisAlignment:
          isOwn ? MainAxisAlignment.end : MainAxisAlignment.start,
      children: [
        Flexible(
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: isOwn
                  ? const Color(0xFF1E3A8A).withValues(alpha: 0.12)
                  : Colors.grey.shade100,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isOwn
                    ? const Color(0xFF1E3A8A).withValues(alpha: 0.3)
                    : Colors.grey.shade300,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  message.message,
                  style: TextStyle(
                    color: isOwn ? const Color(0xFF1E3A8A) : Colors.black87,
                  ),
                ),
                const SizedBox(height: 4),
                if (message.attachmentUrl != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Lampiran: ${message.attachmentUrl!.split('/').last}',
                    style: const TextStyle(fontSize: 11, color: Colors.grey),
                  ),
                ],
                Text(
                  message.createdAt != null
                      ? message.createdAt!.toLocal().toString().substring(11, 16)
                      : '',
                  style: const TextStyle(fontSize: 10, color: Colors.grey),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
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
          Padding(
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
        ],
      ),
    );
  }
}
