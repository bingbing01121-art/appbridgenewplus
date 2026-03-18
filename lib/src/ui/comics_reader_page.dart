/// 该文件实现了漫画阅读器页面，负责显示漫画内容。
/// 它提供了翻页、收藏、主题切换、添加书签等功能，
/// 并通过 AppBridge 机制向外部发送相应的事件通知。
library;

import 'package:flutter/material.dart';
import '../../appbridgenewplus.dart';

/*
 * 漫画阅读器页面
 */
class ComicsReaderPage extends StatefulWidget {
  // 漫画 ID
  final String comicId;
  // 漫画 URL
  final String comicUrl;
  // 漫画标题
  final String comicTitle;

  /*
   * ComicsReaderPage 构造函数
   */
  const ComicsReaderPage({
    super.key,
    required this.comicId,
    required this.comicUrl,
    required this.comicTitle,
  });

  @override
  // 创建状态
  State<ComicsReaderPage> createState() => _ComicsReaderPageState();
}

/*
 * 漫画阅读器页面的状态管理
 */
class _ComicsReaderPageState extends State<ComicsReaderPage> {
  // 硬编码的图片 URL 列表，用于模拟多页漫画
  final List<List<String>> _comicImageUrls = [
    [
      'https://images.pexels.com/photos/30485670/pexels-photo-30485670.jpeg',
    ],
    [
      'https://images.pexels.com/photos/34796140/pexels-photo-34796140.jpeg',
      'https://images.pexels.com/photos/35139495/pexels-photo-35139495.jpeg',
    ],
    [
      'https://images.pexels.com/photos/14733025/pexels-photo-14733025.jpeg',
    ],
    [
      'https://via.placeholder.com/800x600/FF0000/FFFFFF?text=Broken+Image+URL',
      'https://this-url-does-not-exist.com/broken_image.jpg',
    ],
  ];

  // 页面控制器
  late PageController _pageController;
  // 当前页面索引
  int _currentPageIndex = 0;
  // 是否收藏
  bool _isFavorite = false;
  // 当前主题 ('light' 或 'dark')
  String _currentTheme = 'light';
  // 顶部应用栏颜色
  Color _appBarColor = const Color(0xFF007AFF);
  // 底部应用栏颜色
  Color _bottomBarColor = Colors.black54;
  // 文本颜色
  Color _textColor = Colors.white;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _setThemeColors(_currentTheme);

    Future.delayed(const Duration(milliseconds: 500), () {
      if (mounted) {
        Appbridgenew().emitEvent(
          'comics.ready',
          {'id': widget.comicId, 'status': 'success'},
        );
        Appbridgenew().emitEvent(
          'comics.page.change',
          {'id': widget.comicId, 'chapter': 1, 'page': _currentPageIndex + 1},
        );
      }
    });
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  /*
   * 页面改变时的回调
   */
  void _onPageChanged(int index) {
    setState(() {
      _currentPageIndex = index;
    });
    Appbridgenew().emitEvent(
      'comics.page.change',
      {'id': widget.comicId, 'chapter': 1, 'page': _currentPageIndex + 1},
    );
  }

  /*
   * 切换收藏状态
   */
  void _toggleFavorite() {
    setState(() {
      _isFavorite = !_isFavorite;
    });
    final eventName = _isFavorite ? 'comics.fav.add' : 'comics.fav.remove';
    Appbridgenew().emitEvent(
      eventName,
      {
        'id': widget.comicId,
        'isFavorite': _isFavorite,
        'page': _currentPageIndex + 1
      },
    );
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(_isFavorite ? '已收藏' : '已取消收藏')),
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
      'comics.theme.change',
      {'id': widget.comicId, 'theme': _currentTheme},
    );
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
          content: Text('主题已切换为: ${_currentTheme == 'light' ? '亮色' : '暗色'}')),
    );
  }

  /*
   * 设置主题颜色
   */
  void _setThemeColors(String theme) {
    if (theme == 'light') {
      _appBarColor = const Color(0xFF007AFF);
      _bottomBarColor = Colors.black54;
      _textColor = Colors.white;
    } else {
      _appBarColor = Colors.grey[800]!;
      _bottomBarColor = Colors.black87;
      _textColor = Colors.white;
    }
  }

  /*
   * 添加书签
   */
  void _addBookmark() {
    final bookmarkId = 'bookmark_${DateTime.now().millisecondsSinceEpoch}';
    Appbridgenew().emitEvent(
      'comics.bookmark.add',
      {
        'id': widget.comicId,
        'bookmarkId': bookmarkId,
        'page': _currentPageIndex + 1
      },
    );
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('书签已添加至页面 ${_currentPageIndex + 1}')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: true,
      child: Scaffold(
        backgroundColor: _currentTheme == 'dark' ? Colors.black : Colors.white,
        appBar: AppBar(
          backgroundColor: _appBarColor,
          title: Text(
            widget.comicTitle,
            style: TextStyle(
              color: _textColor,
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
          centerTitle: true,
          leading: IconButton(
            icon: Icon(Icons.arrow_back, color: _textColor),
            onPressed: () {
              Navigator.of(context).pop();
            },
          ),
        ),
        body: PageView.builder(
          controller: _pageController,
          itemCount: _comicImageUrls.length,
          onPageChanged: _onPageChanged,
          itemBuilder: (context, pageIndex) {
            return SingleChildScrollView(
              child: Column(
                children: _comicImageUrls[pageIndex].map((imageUrl) {
                  return InteractiveViewer(
                    maxScale: 4.0,
                    minScale: 0.5,
                    child: Image.network(
                      imageUrl,
                      fit: BoxFit.fitWidth,
                      errorBuilder: (context, error, stackTrace) {
                        Appbridgenew().emitEvent(
                          'comics.error',
                          {
                            'id': widget.comicId,
                            'code': -1,
                            'message': '加载图片失败: $imageUrl。错误: $error',
                            'pageIndex': pageIndex,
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
                }).toList(),
              ),
            );
          },
        ),
        bottomNavigationBar: BottomAppBar(
          color: _bottomBarColor,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              IconButton(
                icon: Icon(
                  _isFavorite ? Icons.favorite : Icons.favorite_border,
                  color: _textColor,
                ),
                onPressed: _toggleFavorite,
                tooltip: _isFavorite ? '取消收藏' : '收藏',
              ),
              IconButton(
                icon: Icon(
                  _currentTheme == 'light' ? Icons.light_mode : Icons.dark_mode,
                  color: _textColor,
                ),
                onPressed: _toggleTheme,
                tooltip: '切换主题',
              ),
              IconButton(
                icon: Icon(Icons.bookmark_add, color: _textColor),
                onPressed: _addBookmark,
                tooltip: '添加书签',
              ),
              IconButton(
                icon: Icon(Icons.arrow_back_ios, color: _textColor),
                onPressed: _currentPageIndex > 0
                    ? () {
                        _pageController.previousPage(
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.easeIn,
                        );
                      }
                    : null,
                tooltip: '上一页',
              ),
              Text(
                '${_currentPageIndex + 1} / ${_comicImageUrls.length}',
                style: TextStyle(color: _textColor, fontSize: 16),
              ),
              IconButton(
                icon: Icon(Icons.arrow_forward_ios, color: _textColor),
                onPressed: _currentPageIndex < _comicImageUrls.length - 1
                    ? () {
                        _pageController.nextPage(
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.easeIn,
                        );
                      }
                    : null,
                tooltip: '下一页',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
