import 'package:flutter/material.dart';
import '../../appbridgenewplus.dart';

/*
 * 帖子阅读器页面
 */
class PostReaderPage extends StatefulWidget {
  // 帖子 ID
  final String postId;
  // 帖子 URL
  final String postUrl;
  // 帖子标题
  final String postTitle;

  /*
   * PostReaderPage 构造函数
   */
  const PostReaderPage({
    super.key,
    required this.postId,
    required this.postUrl,
    required this.postTitle,
  });

  @override
  // 创建状态
  State<PostReaderPage> createState() => _PostReaderPageState();
}

/*
 * 帖子阅读器页面的状态管理
 */
class _PostReaderPageState extends State<PostReaderPage> {
  // 硬编码的帖子内容示例
  final List<Map<String, String>> _postContent = [
    {
      'type': 'text',
      'content': '这是一篇演示帖子。Flutter 提供了强大的 UI 渲染能力，可以轻松构建图文混排的界面，为用户带来流畅的阅读体验。'
    },
    {
      'type': 'image',
      'url':
          'https://images.pexels.com/photos/1779487/pexels-photo-1779487.jpeg?auto=compress&cs=tinysrgb&w=1260&h=750&dpr=2'
    },
    {
      'type': 'text',
      'content':
          '本文旨在深入探讨 Flutter 在构建复杂内容展示界面的优势，尤其是在处理混合了文字、图片、乃至视频等多种媒体类型时。Flutter 的声明式 UI 框架能够让我们以更直观的方式描述界面，而其高性能的渲染引擎则确保了界面的流畅度。'
    },
    {
      'type': 'image',
      'url':
          'https://images.pexels.com/photos/3861969/pexels-photo-3861969.jpeg?auto=compress&cs=tinysrgb&w=1260&h=750&dpr=2'
    },
    {
      'type': 'text',
      'content':
          '一个典型的帖子应用，通常需要展示标题、作者信息、发布时间、正文内容、配图，甚至评论区。在 Flutter 中，这些元素都可以通过组合各种 Widget 来实现，例如 `Text` 用于文字，`Image.network` 用于网络图片，`ListView` 或 `Column` 用于布局。'
    },
    {
      'type': 'image',
      'url':
          'https://images.pexels.com/photos/3183197/pexels-photo-3183197.jpeg?auto=compress&cs=tinysrgb&w=1260&h=750&dpr=2'
    },
    {
      'type': 'text',
      'content':
          '通过 `SingleChildScrollView`，我们可以确保内容超出屏幕时能够正常滚动，而 `Padding` 和 `Theme.of(context).textTheme` 则帮助我们实现一致的间距和字体样式，从而提升整体的美观度。'
    },
    {
      'type': 'image',
      'url':
          'https://images.pexels.com/photos/163097/mobile-phone-android-apps-phone-163097.jpeg?auto=compress&cs=tinysrgb&w=1260&h=750&dpr=2'
    },
    {
      'type': 'text',
      'content':
          '此外，我们还为图片加载添加了 `loadingBuilder` 和 `errorBuilder`。`loadingBuilder` 可以在图片加载时显示进度指示器，提升用户体验；`errorBuilder` 则能在图片加载失败时显示一个友好的错误提示，并向 H5 发送 `post.error` 事件，便于 H5 及时处理或反馈。'
    },
    {
      'type': 'image',
      'url':
          'https://images.pexels.com/photos/20780281/pexels-photo-20780281/free-photo-of-a-person-working-on-a-laptop.jpeg?auto=compress&cs=tinysrgb&w=1260&h=750&dpr=2'
    },
    {
      'type': 'text',
      'content': '希望通过这个详细的演示，您能更全面地了解 Flutter 在构建高性能、高可定制性混合应用方面的潜力。感谢您的关注！'
    },
    {
      'type': 'text',
      'content':
          '这是一个额外的长段落，用于测试滚动行为。Flutter 的弹性滚动物理特性使其在各种设备上都能提供平滑的用户体验，无论是快速滑动还是精细滚动，都能保持内容的连贯性和响应性。这种一致性在跨平台应用开发中尤为重要，因为它减少了针对不同平台进行滚动行为优化的工作量。同时，Flutter 强大的布局系统，如 `Column` 和 `Row`，可以轻松地组织复杂的图文内容，配合 `Expanded` 和 `Flexible` 等 Widget，实现响应式设计，适配不同屏幕尺寸和方向。这使得开发人员可以专注于内容的呈现，而不是在布局细节上花费过多时间。'
    },
  ];

  // 是否收藏
  bool _isFavorite = false;
  // 当前主题 ('light' 或 'dark')
  String _currentTheme = 'light';

  // 顶部应用栏颜色
  Color _appBarColor = const Color(0xFF007AFF);
  // 底部应用栏颜色
  Color _bottomBarColor = const Color(0xFF007AFF).withOpacity(0.8);
  // 正文文本颜色
  Color _bodyTextColor = Colors.black;
  // 图标和标题颜色
  Color _iconAndTitleColor = Colors.white;

  @override
  void initState() {
    super.initState();
    _setThemeColors(_currentTheme);

    Future.delayed(const Duration(milliseconds: 500), () {
      if (mounted) {
        Appbridgenew().emitEvent(
          'post.ready',
          {'id': widget.postId, 'status': 'success'},
        );
      }
    });
  }

  @override
  void dispose() {
    super.dispose();
  }

  /*
   * 切换收藏状态
   */
  void _toggleFavorite() {
    setState(() {
      _isFavorite = !_isFavorite;
    });
    final eventName = _isFavorite ? 'post.fav.add' : 'post.fav.remove';
    Appbridgenew().emitEvent(
      eventName,
      {'id': widget.postId, 'isFavorite': _isFavorite},
    );
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(_isFavorite ? '已收藏帖子' : '已取消收藏帖子')),
    );
  }

  /*
   * 切换主题
   */
  void _toggleTheme() {
    setState(() {
      _currentTheme = (_currentTheme == 'light') ? 'dark' : 'light';
      _setThemeColors(_currentTheme);
    });
    Appbridgenew().emitEvent(
      'post.theme.change',
      {'id': widget.postId, 'theme': _currentTheme},
    );
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
          content: Text('主题已切换为: ${_currentTheme == 'light' ? '亮色' : '暗色'}')),
    );
  }

  /*
   * 添加评论
   */
  void _addComment() {
    final commentId = 'comment_${DateTime.now().millisecondsSinceEpoch}';
    const commentText = '这是一条来自 Flutter 帖子的模拟评论。';
    Appbridgenew().emitEvent(
      'post.comment.add',
      {'id': widget.postId, 'commentId': commentId, 'commentText': commentText},
    );
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('已添加模拟评论')),
    );
  }

  /*
   * 设置主题颜色
   */
  void _setThemeColors(String theme) {
    if (theme == 'light') {
      _appBarColor = const Color(0xFF007AFF);
      _bottomBarColor = _appBarColor.withOpacity(0.8);
      _bodyTextColor = Colors.black;
      _iconAndTitleColor = Colors.white;
    } else {
      _appBarColor = Colors.grey[800]!;
      _bottomBarColor = _appBarColor.withOpacity(0.8);
      _bodyTextColor = Colors.white;
      _iconAndTitleColor = Colors.white;
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: true,
      onPopInvoked: (didPop) {
        if (didPop) {
          Appbridgenew().emitEvent(
            'post.dismissed',
            {'id': widget.postId},
          );
        }
      },
      child: Scaffold(
        backgroundColor: _currentTheme == 'dark' ? Colors.black : Colors.white,
        appBar: AppBar(
          backgroundColor: _appBarColor,
          title: Text(
            widget.postTitle,
            style: TextStyle(
              color: _iconAndTitleColor,
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
          centerTitle: true,
          leading: IconButton(
            icon: Icon(Icons.arrow_back, color: _iconAndTitleColor),
            onPressed: () {
              Navigator.of(context).pop();
            },
          ),
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: _postContent.map((item) {
              if (item['type'] == 'text') {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8.0),
                  child: Text(
                    item['content']!,
                    style: Theme.of(context)
                        .textTheme
                        .bodyLarge
                        ?.copyWith(color: _bodyTextColor),
                  ),
                );
              } else if (item['type'] == 'image') {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8.0),
                  child: Image.network(
                    item['url']!,
                    fit: BoxFit.cover,
                    loadingBuilder: (context, child, loadingProgress) {
                      if (loadingProgress == null) return child;
                      return Center(
                        child: CircularProgressIndicator(
                          value: loadingProgress.expectedTotalBytes != null
                              ? loadingProgress.cumulativeBytesLoaded /
                                  loadingProgress.expectedTotalBytes!
                              : null,
                        ),
                      );
                    },
                    errorBuilder: (context, error, stackTrace) {
                      Appbridgenew().emitEvent(
                        'post.error',
                        {
                          'id': widget.postId,
                          'code': -1,
                          'message': '加载图片失败: ${item['url']}。错误: $error',
                        },
                      );
                      return Container(
                        height: 200,
                        color: Colors.grey[300],
                        child: const Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.broken_image,
                                  size: 50, color: Colors.grey),
                              Text('加载图片失败',
                                  style: TextStyle(color: Colors.grey)),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                );
              }
              return const SizedBox.shrink();
            }).toList(),
          ),
        ),
        bottomNavigationBar: BottomAppBar(
          color: _bottomBarColor,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              IconButton(
                icon: Icon(
                  _isFavorite ? Icons.favorite : Icons.favorite_border,
                  color: _iconAndTitleColor,
                ),
                onPressed: _toggleFavorite,
                tooltip: _isFavorite ? '取消收藏' : '收藏',
              ),
              IconButton(
                icon: Icon(
                  _currentTheme == 'light' ? Icons.light_mode : Icons.dark_mode,
                  color: _iconAndTitleColor,
                ),
                onPressed: _toggleTheme,
                tooltip: '切换主题',
              ),
              IconButton(
                icon: Icon(Icons.comment, color: _iconAndTitleColor),
                onPressed: _addComment,
                tooltip: '添加评论',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
