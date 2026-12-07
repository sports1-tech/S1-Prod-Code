/// A post on the community feed (Twitter / Threads style).
class CommunityPost {
  final String id;
  final String authorId;
  final String authorName;
  final String? authorPhotoUrl;
  final String body;
  final DateTime createdAt;

  /// User ids who liked this post (+1 each).
  List<String> likedByUserIds;

  CommunityPost({
    required this.id,
    required this.authorId,
    required this.authorName,
    this.authorPhotoUrl,
    required this.body,
    required this.createdAt,
    List<String>? likedByUserIds,
  }) : likedByUserIds = likedByUserIds ?? [];

  int get likeCount => likedByUserIds.length;

  bool likedBy(String userId) => likedByUserIds.contains(userId);
}
