import 'package:flutter/material.dart';

import '../models/community_models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/app_shell.dart';
import '../widgets/common.dart';
import '../widgets/user_avatar.dart';

/// Community feed — share thoughts, match highlights, and tournament buzz.
class CommunityPage extends StatefulWidget {
  const CommunityPage({super.key});

  @override
  State<CommunityPage> createState() => _CommunityPageState();
}

class _CommunityPageState extends State<CommunityPage> {
  static const _maxChars = 500;
  final _compose = TextEditingController();
  final _focus = FocusNode();

  @override
  void dispose() {
    _compose.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _submit() {
    final id = AppState.instance.createPost(_compose.text);
    if (id == null) return;
    _compose.clear();
    _focus.unfocus();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      body: ListenableBuilder(
        listenable: AppState.instance,
        builder: (context, _) {
          final state = AppState.instance;
          final user = state.currentUser;
          final posts = state.feedPosts;

          return PageWidth(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SoftCard(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: AppColors.court.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              Icons.forum_outlined,
                              color: AppColors.court,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Community',
                                  style: Theme.of(context)
                                      .textTheme
                                      .headlineSmall
                                      ?.copyWith(fontWeight: FontWeight.w800),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Share thoughts, match highlights, and tournament buzz',
                                  style: TextStyle(color: AppColors.textSecondary),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (user != null) ...[
                        const SizedBox(height: 20),
                        _ComposeBox(
                          userName: user.name,
                          userInitials: user.initials,
                          userPhotoUrl: user.photoUrl,
                          controller: _compose,
                          focusNode: _focus,
                          maxChars: _maxChars,
                          onSubmit: _submit,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                if (posts.isEmpty)
                  const SoftCard(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: EmptyStateBox(
                        'No posts yet.\nBe the first to share something with the community!',
                      ),
                    ),
                  )
                else
                  SoftCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        for (var i = 0; i < posts.length; i++) ...[
                          if (i > 0)
                            Divider(height: 1, color: AppColors.divider),
                          _PostTile(
                            post: posts[i],
                            currentUserId: user?.id,
                            onLike: () => setState(
                              () => AppState.instance.togglePostLike(posts[i].id),
                            ),
                            onDelete: () => setState(
                              () => AppState.instance.deletePost(posts[i].id),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                const SizedBox(height: 32),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _ComposeBox extends StatefulWidget {
  final String userName;
  final String userInitials;
  final String? userPhotoUrl;
  final TextEditingController controller;
  final FocusNode focusNode;
  final int maxChars;
  final VoidCallback onSubmit;

  const _ComposeBox({
    required this.userName,
    required this.userInitials,
    this.userPhotoUrl,
    required this.controller,
    required this.focusNode,
    required this.maxChars,
    required this.onSubmit,
  });

  @override
  State<_ComposeBox> createState() => _ComposeBoxState();
}

class _ComposeBoxState extends State<_ComposeBox> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onTextChanged);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onTextChanged);
    super.dispose();
  }

  void _onTextChanged() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final len = widget.controller.text.length;
    final canPost =
        widget.controller.text.trim().isNotEmpty && len <= widget.maxChars;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        UserAvatar(
          initials: widget.userInitials,
          photoUrl: widget.userPhotoUrl,
          radius: 20,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: widget.controller,
                focusNode: widget.focusNode,
                maxLines: 4,
                minLines: 2,
                maxLength: widget.maxChars,
                decoration: InputDecoration(
                  hintText: "What's on your mind, ${widget.userName.split(' ').first}?",
                  counterText: '',
                  filled: true,
                  fillColor: AppColors.surfaceMuted,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Text(
                    '$len / ${widget.maxChars}',
                    style: TextStyle(
                      fontSize: 12,
                      color: len > widget.maxChars
                          ? AppColors.live
                          : AppColors.textSecondary,
                    ),
                  ),
                  const Spacer(),
                  FilledButton(
                    onPressed: canPost ? widget.onSubmit : null,
                    child: const Text('Post'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PostTile extends StatelessWidget {
  final CommunityPost post;
  final String? currentUserId;
  final VoidCallback onLike;
  final VoidCallback onDelete;

  const _PostTile({
    required this.post,
    this.currentUserId,
    required this.onLike,
    required this.onDelete,
  });

  String get _initials {
    final words = post.authorName.split(' ').where((w) => w.isNotEmpty).take(2);
    return words.map((w) => w[0]).join().toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final isOwn = currentUserId != null && post.authorId == currentUserId;
    final liked = currentUserId != null && post.likedBy(currentUserId!);

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 12, 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          UserAvatar(
            initials: _initials,
            photoUrl: post.authorPhotoUrl,
            radius: 20,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      post.authorName,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: AppColors.navy,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '· ${Fmt.timeAgo(post.createdAt)}',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                    if (isOwn) ...[
                      const Spacer(),
                      PopupMenuButton<String>(
                        icon: Icon(
                          Icons.more_horiz,
                          size: 20,
                          color: AppColors.textSecondary,
                        ),
                        onSelected: (v) {
                          if (v == 'delete') onDelete();
                        },
                        itemBuilder: (_) => [
                          const PopupMenuItem(
                            value: 'delete',
                            child: Text('Delete post'),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  post.body,
                  style: const TextStyle(
                    height: 1.45,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    InkWell(
                      onTap: currentUserId == null ? null : onLike,
                      borderRadius: BorderRadius.circular(20),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              liked
                                  ? Icons.favorite
                                  : Icons.favorite_border,
                              size: 18,
                              color: liked
                                  ? AppColors.live
                                  : AppColors.textSecondary,
                            ),
                            if (post.likeCount > 0) ...[
                              const SizedBox(width: 4),
                              Text(
                                '${post.likeCount}',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: liked
                                      ? AppColors.live
                                      : AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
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
