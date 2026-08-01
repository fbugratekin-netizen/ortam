import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';
import 'package:ortam_app/features/profile/data/local_profile_store.dart';
import 'package:ortam_app/features/university/data/local_campus_feed_store.dart';
import 'package:ortam_app/features/university/domain/campus_post.dart';

class PostCommentsScreen extends StatefulWidget {
  const PostCommentsScreen({required this.postId, super.key});

  final String postId;

  @override
  State<PostCommentsScreen> createState() => _PostCommentsScreenState();
}

class _PostCommentsScreenState extends State<PostCommentsScreen> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  CampusPost? _post;
  CampusComment? _replyingTo;
  bool _isLoading = true;
  bool _isSending = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final post = await LocalCampusFeedStore.findById(widget.postId);
    if (!mounted) return;
    setState(() {
      _post = post;
      _isLoading = false;
    });
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _isSending || _post == null) return;
    setState(() => _isSending = true);
    try {
      final profile = await LocalProfileStore.load();
      final updated = await LocalCampusFeedStore.addComment(
        postId: widget.postId,
        authorId: 'current_user',
        authorName: profile.displayName,
        body: text,
        parentCommentId: _replyingTo?.id,
      );
      if (!mounted) return;
      setState(() {
        _post = updated;
        _isSending = false;
        _replyingTo = null;
        _controller.clear();
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _isSending = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Yorum gönderilemedi. Tekrar dene.')),
      );
    }
  }

  Future<void> _toggleCommentLike(CampusComment comment) async {
    final updated = await LocalCampusFeedStore.toggleCommentLike(
      postId: widget.postId,
      commentId: comment.id,
    );
    if (!mounted) return;
    setState(() => _post = updated);
  }

  Future<void> _deleteComment(CampusComment comment) async {
    final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Yorum silinsin mi?'),
            content: const Text(
              'Yorum ve ona verilmiş alt yanıtlar akıştan tamamen kaldırılacak.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Vazgeç'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: OrtamColors.danger,
                ),
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Sil'),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed) return;
    final updated = await LocalCampusFeedStore.deleteComment(
      postId: widget.postId,
      commentId: comment.id,
    );
    if (!mounted) return;
    setState(() {
      _post = updated;
      if (_replyingTo?.id == comment.id) _replyingTo = null;
    });
  }

  void _startReply(CampusComment comment) {
    setState(() => _replyingTo = comment);
    _focusNode.requestFocus();
  }

  String _time(int epoch) {
    final date = DateTime.fromMillisecondsSinceEpoch(epoch);
    final hour = date.hour.toString().padLeft(2, '0');
    final minute = date.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }

  List<CampusComment> _childrenOf(String? parentId) {
    final comments = _post?.comments ?? const <CampusComment>[];
    return comments
        .where((comment) => comment.parentCommentId == parentId)
        .toList(growable: false)
      ..sort((a, b) => a.createdAtEpoch.compareTo(b.createdAtEpoch));
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final post = _post;
    if (post == null) {
      return Scaffold(
        appBar: AppBar(backgroundColor: Colors.transparent),
        body: const Center(child: Text('Gönderi bulunamadı.')),
      );
    }

    return Scaffold(
      backgroundColor: OrtamColors.background,
      appBar: AppBar(
        backgroundColor: OrtamColors.background,
        title: const Text('Yorumlar'),
      ),
      body: SafeArea(
        top: false,
        bottom: false,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 18),
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: OrtamColors.surface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: OrtamColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            GestureDetector(
                              onTap: () => context.push(
                                '/user/${post.authorId}?name=${Uri.encodeQueryComponent(post.authorName)}',
                              ),
                              child: CircleAvatar(
                                child: Text(
                                  post.authorName.isEmpty
                                      ? '?'
                                      : post.authorName
                                          .substring(0, 1)
                                          .toUpperCase(),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                post.authorName,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(post.body, style: const TextStyle(height: 1.45)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    '${post.comments.length} yorum',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (post.comments.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 28),
                      child: Center(
                        child: Text(
                          'Henüz yorum yok. İlk yorumu sen yaz.',
                          style: TextStyle(color: OrtamColors.textSecondary),
                        ),
                      ),
                    )
                  else
                    for (final comment in _childrenOf(null))
                      _CommentThread(
                        comment: comment,
                        childrenOf: _childrenOf,
                        timeLabel: _time,
                        onOpenProfile: (item) => context.push(
                          '/user/${item.authorId}?name=${Uri.encodeQueryComponent(item.authorName)}',
                        ),
                        onLike: _toggleCommentLike,
                        onReply: _startReply,
                        onDelete: _deleteComment,
                      ),
                ],
              ),
            ),
            Container(
              padding: EdgeInsets.fromLTRB(
                12,
                8,
                12,
                MediaQuery.paddingOf(context).bottom + 8,
              ),
              decoration: const BoxDecoration(
                color: OrtamColors.surface,
                border: Border(top: BorderSide(color: OrtamColors.borderSoft)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_replyingTo != null)
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: OrtamColors.uni.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.reply_rounded,
                            size: 18,
                            color: OrtamColors.uni,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${_replyingTo!.authorName} adlı kullanıcıya yanıt veriyorsun',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            onPressed: () => setState(() => _replyingTo = null),
                            icon: const Icon(Icons.close_rounded, size: 18),
                          ),
                        ],
                      ),
                    ),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _controller,
                          focusNode: _focusNode,
                          enabled: !_isSending,
                          maxLines: 3,
                          minLines: 1,
                          textCapitalization: TextCapitalization.sentences,
                          decoration: const InputDecoration(
                            hintText: 'Yorum yaz',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        tooltip: 'Yorumu gönder',
                        onPressed: _isSending ? null : _send,
                        icon:
                            const Icon(Icons.send_rounded, color: Colors.black),
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.white,
                          disabledBackgroundColor:
                              Colors.white.withValues(alpha: 0.45),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CommentThread extends StatelessWidget {
  const _CommentThread({
    required this.comment,
    required this.childrenOf,
    required this.timeLabel,
    required this.onOpenProfile,
    required this.onLike,
    required this.onReply,
    required this.onDelete,
    this.depth = 0,
  });

  final CampusComment comment;
  final List<CampusComment> Function(String? parentId) childrenOf;
  final String Function(int epoch) timeLabel;
  final ValueChanged<CampusComment> onOpenProfile;
  final ValueChanged<CampusComment> onLike;
  final ValueChanged<CampusComment> onReply;
  final ValueChanged<CampusComment> onDelete;
  final int depth;

  @override
  Widget build(BuildContext context) {
    final children = childrenOf(comment.id);
    final inset = (depth.clamp(0, 3) * 22).toDouble();
    return Padding(
      padding: EdgeInsets.only(left: inset, bottom: 10),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (depth > 0)
              Container(
                width: 2,
                margin: const EdgeInsets.only(right: 10),
                decoration: BoxDecoration(
                  color: OrtamColors.uni.withValues(alpha: 0.30),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            Expanded(
              child: Column(
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: depth == 0
                          ? OrtamColors.surface
                          : OrtamColors.surfaceRaised,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: OrtamColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            InkWell(
                              onTap: () => onOpenProfile(comment),
                              customBorder: const CircleBorder(),
                              child: CircleAvatar(
                                radius: 17,
                                child: Text(
                                  comment.authorName.isEmpty
                                      ? '?'
                                      : comment.authorName
                                          .substring(0, 1)
                                          .toUpperCase(),
                                ),
                              ),
                            ),
                            const SizedBox(width: 9),
                            Expanded(
                              child: InkWell(
                                onTap: () => onOpenProfile(comment),
                                child: Text(
                                  comment.authorName,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                            ),
                            Text(
                              timeLabel(comment.createdAtEpoch),
                              style: const TextStyle(
                                color: OrtamColors.textMuted,
                                fontSize: 10,
                              ),
                            ),
                            if (comment.authorId == 'current_user')
                              PopupMenuButton<String>(
                                tooltip: 'Yorum işlemleri',
                                padding: EdgeInsets.zero,
                                iconSize: 18,
                                onSelected: (value) {
                                  if (value == 'delete') onDelete(comment);
                                },
                                itemBuilder: (context) => const [
                                  PopupMenuItem(
                                    value: 'delete',
                                    child: Text('Yorumu sil'),
                                  ),
                                ],
                              ),
                          ],
                        ),
                        const SizedBox(height: 9),
                        Text(comment.body, style: const TextStyle(height: 1.4)),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            TextButton.icon(
                              onPressed: () => onLike(comment),
                              icon: Icon(
                                comment.likedByMe
                                    ? Icons.favorite_rounded
                                    : Icons.favorite_border_rounded,
                                size: 17,
                                color: comment.likedByMe
                                    ? Colors.redAccent
                                    : OrtamColors.textSecondary,
                              ),
                              label: Text('${comment.likeCount}'),
                              style: TextButton.styleFrom(
                                foregroundColor: comment.likedByMe
                                    ? Colors.redAccent
                                    : OrtamColors.textSecondary,
                                visualDensity: VisualDensity.compact,
                              ),
                            ),
                            TextButton.icon(
                              onPressed: () => onReply(comment),
                              icon: const Icon(Icons.reply_rounded, size: 17),
                              label: const Text('Yanıtla'),
                              style: TextButton.styleFrom(
                                foregroundColor: OrtamColors.textSecondary,
                                visualDensity: VisualDensity.compact,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (children.isNotEmpty)
                    for (final child in children)
                      _CommentThread(
                        comment: child,
                        childrenOf: childrenOf,
                        timeLabel: timeLabel,
                        onOpenProfile: onOpenProfile,
                        onLike: onLike,
                        onReply: onReply,
                        onDelete: onDelete,
                        depth: depth + 1,
                      ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
