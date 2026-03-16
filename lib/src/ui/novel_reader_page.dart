import 'package:appbridgenewplus/appbridgenew.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'dart:convert';

/*
 * 小说章节模型
 */
class Chapter {
  // 章节 ID
  final String id;
  // 章节标题
  final String title;
  // 章节内容
  final String content;

  /*
   * Chapter 构造函数
   */
  Chapter({required this.id, required this.title, required this.content});

  /*
   * 从 JSON 创建 Chapter 实例
   */
  factory Chapter.fromJson(Map<String, dynamic> json) {
    return Chapter(
      id: json['id'],
      title: json['title'],
      content: json['content'],
    );
  }
}

/*
 * 小说阅读器页面
 */
class NovelReaderPage extends StatefulWidget {
  // 小说 ID
  final String? novelId;
  // 小说 URL
  final String? novelUrl;
  // 小说标题
  final String? novelTitle;
  // AppBridge 实例
  final Appbridgenew appBridge;

  /*
   * NovelReaderPage 构造函数
   */
  const NovelReaderPage({
    Key? key,
    this.novelId,
    this.novelUrl,
    this.novelTitle,
    required this.appBridge,
  }) : super(key: key);

  @override
  // 创建状态
  _NovelReaderPageState createState() => _NovelReaderPageState();
}

/*
 * 小说阅读器页面的状态管理
 */
class _NovelReaderPageState extends State<NovelReaderPage> {
  // Flutter TTS 实例
  FlutterTts _flutterTts = FlutterTts();
  // 是否正在朗读
  bool _isReadingAloud = false;

  // 存储所有章节
  List<Chapter> _chapters = [];

  // 当前章节索引
  int _currentChapterIndex = 0;

  // 当前章节的页面列表
  List<String> _pages = [];

  // 页面控制器
  late PageController _pageController;

  // 当前页面索引（从 1 开始）
  int _currentPage = 1;

  // 当前章节的总页数
  int _totalPages = 0;

  // 当前字体大小
  double _fontSize = 16.0;

  // 文本内容的内边距
  final double _kPadding = 16.0;

  // 收藏状态
  bool _isCollected = false;

  // 当前主题模式
  late ThemeMode _currentThemeMode;

  // 顶部应用栏颜色
  late Color _appBarColor;

  // 顶部应用栏前景颜色
  late Color _appBarForegroundColor;

  // 底部应用栏颜色
  late Color _bottomBarColor;
  // 底部应用栏前景颜色
  late Color _bottomBarForegroundColor;

  // 文本颜色
  late Color _textColor;

  // 脚手架背景颜色
  late Color _scaffoldBackgroundColor;

  @override
  void initState() {
    super.initState();
    widget.appBridge.setNovelReaderActive(true);

    _pageController = PageController(initialPage: _currentPage - 1);
    _pageController.addListener(() {
      final newPage = _pageController.page!.round() + 1;
      if (newPage != _currentPage) {
        setState(() {
          _currentPage = newPage;
          if (_chapters.isNotEmpty) {
            final chapterId = _chapters[_currentChapterIndex].id;
            final progress = '$_currentPage/$_totalPages';
            widget.appBridge.emitEvent(
              'book.page.change',
              {
                'chapterId': chapterId,
                'page': _currentPage,
              },
            );
            widget.appBridge.emitEvent(
              'book.progress.update',
              {
                'chapterId': chapterId,
                'progress': progress,
              },
            );
          }
        });
        if (_isReadingAloud) {
          _flutterTts.stop();
          if (_pages.isNotEmpty && _currentPage > 0 && _currentPage <= _pages.length) {
            _flutterTts.speak(_pages[_currentPage - 1]);
          }
        }
      }
    });
    _currentThemeMode = ThemeMode.light;
    _setThemeColors(_currentThemeMode);
    _loadNovelContent();
    _initTts();
    widget.appBridge.setNovelReaderActive(true);
  }

  /*
   * 初始化 TTS
   */
  void _initTts() async {
    await _flutterTts.setLanguage("zh-CN");
    _flutterTts.setCompletionHandler(() {
      setState(() {
        _isReadingAloud = false;
        widget.appBridge.emitEvent(
          'book.tts.stop',
          {},
        );
      });
    });
  }

  /*
   * 设置主题颜色
   */
  void _setThemeColors(ThemeMode themeMode) {
    _appBarColor = const Color(0xFF007AFF);
    _appBarForegroundColor = Colors.white;
    _bottomBarForegroundColor = Colors.white;

    if (themeMode == ThemeMode.light) {
      _bottomBarColor = Colors.black54;
      _textColor = Colors.black87;
      _scaffoldBackgroundColor = Colors.white;
    } else {
      _bottomBarColor = Colors.black87;
      _textColor = Colors.white;
      _scaffoldBackgroundColor = Colors.grey[850]!;
    }
  }

  @override
  void dispose() {
    widget.appBridge.notifyNovelReaderDismissed();
    _flutterTts.stop();
    _pageController.dispose();
    super.dispose();
  }

  /*
   * 加载小说内容
   */
  Future<void> _loadNovelContent() async {
    try {
      String jsonString = await rootBundle.loadString('packages/appbridgenewplus/assets/sample_novel.txt');
  
      final List<dynamic> jsonList = json.decode(jsonString);
      setState(() {
        _chapters = jsonList.map((json) => Chapter.fromJson(json)).toList();
        _currentChapterIndex = 0;
        widget.appBridge.emitEvent(
          'book.ready',
          {},
        );
      });
    } catch (e) {
      widget.appBridge.emitEvent(
        'book.error',
        {
          'message': e.toString(),
        },
      );
  
      setState(() {
        _chapters = [];
        _pages = ['加载小说内容出错: $e'];
        _totalPages = 1;
      });
    }
  }

  /*
   * 分页内容
   */
  List<String> _paginateContent(BoxConstraints constraints) {
    List<String> paginatedText = [];
    if (_chapters.isEmpty || _currentChapterIndex >= _chapters.length) {
      return ['没有可显示的章节。'];
    }
    final String chapterContent = _chapters[_currentChapterIndex].content;
    if (chapterContent.isEmpty) {
      return ['本章为空。'];
    }
    final double textWidth = constraints.maxWidth - (_kPadding * 2);
    final double textHeight = constraints.maxHeight - (_kPadding * 2);

    TextPainter textPainter = TextPainter(
      textDirection: TextDirection.ltr,
      text: TextSpan(
        text: chapterContent,
        style: TextStyle(fontSize: _fontSize),
      ),
    );
    textPainter.layout(maxWidth: textWidth);
                        int startIndex = 0;
                        while (startIndex < chapterContent.length) {
                          final remainingContent = chapterContent.substring(startIndex);
                          TextPainter currentPageTextPainter = TextPainter(
                            textDirection: TextDirection.ltr,
                            text: TextSpan(
                              text: remainingContent,
                              style: TextStyle(fontSize: _fontSize),
                            ),
                          );
                          currentPageTextPainter.layout(maxWidth: textWidth);

                          TextPosition endPosition = currentPageTextPainter.getPositionForOffset(Offset(textWidth, textHeight));
                          int pageEndIndex = currentPageTextPainter.getOffsetBefore(endPosition.offset) ?? remainingContent.length;

                          if (pageEndIndex <= 0 && remainingContent.isNotEmpty) {
                              pageEndIndex = 1;
                          }
                          
                          if (pageEndIndex > 0) {
                            paginatedText.add(remainingContent.substring(0, pageEndIndex));
                            startIndex += pageEndIndex;
                          } else {
                            break;
                          }
                        }

    return paginatedText;
  }

  /*
   * 加载章节内容并分页
   */
  void _loadChapterContentAndPaginate() {
    setState(() {
      _pages = [];
      _currentPage = 1;
      if (_pageController.hasClients) {
        _pageController.jumpToPage(0);
      }
    });
  }

  /*
   * 返回按钮点击
   */
  void _onBackButtonPressed() {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('已返回上一页')),
      );
    } else {
    }
  }

  /*
   * 上一页
   */
  void _onPreviousPage() {
    if (_currentPage > 1) {
      _pageController.previousPage(duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
    } else if (_currentChapterIndex > 0) {
      _currentChapterIndex--;
      _loadChapterContentAndPaginate();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('已经是第一章的第一页了')),
      );
    }
  }

  /*
   * 下一页
   */
  void _onNextPage() {
    if (_currentPage < _totalPages) {
      _pageController.nextPage(duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
    } else if (_currentChapterIndex < _chapters.length - 1) {
      _currentChapterIndex++;
      _loadChapterContentAndPaginate();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('已经是最后一章的最后一页了')),
      );
    }
  }

  /*
   * 收藏/取消收藏
   */
  void _onCollect() {
    setState(() {
      _isCollected = !_isCollected;
      if (_isCollected) {
        widget.appBridge.emitEvent(
          'book.fav.add',
          {
            'novelId': widget.novelId,
          },
        );
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('已收藏')),
        );
      } else {
        widget.appBridge.emitEvent(
          'book.fav.remove',
          {
            'novelId': widget.novelId,
          },
        );
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('已取消收藏')),
        );
      }
    });
  }

  /*
   * 切换主题
   */
  void _onThemeSwitch() {
    final newThemeMode = _currentThemeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;

    widget.appBridge.onThemeChange?.call(newThemeMode == ThemeMode.dark ? 'dark' : 'light');
    widget.appBridge.emitEvent(
      'book.theme.change',
      {
        'theme': newThemeMode.toString().split('.').last,
      },
    );

    setState(() {
      _currentThemeMode = newThemeMode;
      _setThemeColors(_currentThemeMode);
    });

    final snackBarContent = newThemeMode == ThemeMode.dark ? '已切换为夜间模式' : '已切换为日间模式';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(snackBarContent)),
    );
  }

  /*
   * 添加书签
   */
  void _onAddBookmark() {
    final chapterId = _chapters.isNotEmpty ? _chapters[_currentChapterIndex].id : null;
    widget.appBridge.emitEvent(
      'book.bookmark.add',
      {
        'novelId': widget.novelId,
        'chapterId': chapterId,
      },
    );
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('已添加书签')),
    );
  }

  /*
   * 语音朗读
   */
  void _onReadAloud() async {
    if (_isReadingAloud) {
      await _stopReading();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('已停止朗读')),
      );
    } else {
      if (_pages.isNotEmpty && _currentPage > 0 && _currentPage <= _pages.length) {
        setState(() {
          _isReadingAloud = true;
        });
        final chapterId = _chapters.isNotEmpty ? _chapters[_currentChapterIndex].id : null;
        widget.appBridge.emitEvent(
          'book.tts.start',
          {
            'novelId': widget.novelId,
            'chapterId': chapterId,
          },
        );
        await _flutterTts.speak(_pages[_currentPage - 1]);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('开始朗读当前页面')),
        );
      }
    }
  }

  /*
   * 停止朗读
   */
  Future<void> _stopReading() async {
    await _flutterTts.stop();
    widget.appBridge.emitEvent(
      'book.tts.stop',
      {},
    );
    setState(() {
      _isReadingAloud = false;
    });
  }

  /*
   * 调整字号
   */
  void _onFontSizeChange() {
    setState(() {
      _fontSize += 2.0;
      if (_fontSize > 30.0) _fontSize = 18.0;
      widget.appBridge.emitEvent(
        'book.font.change',
        {
          'size': _fontSize,
        },
      );
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('字号已调整为: $_fontSize')),
      );
      _pages = [];
      _totalPages = 0;
    });
  }

  /*
   * 移除书签
   */
  void _onRemoveBookmark() {
    final chapterId = _chapters.isNotEmpty ? _chapters[_currentChapterIndex].id : null;
    widget.appBridge.emitEvent(
      'book.bookmark.remove',
      {
        'novelId': widget.novelId,
        'chapterId': chapterId,
      },
    );
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('已移除书签')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: _appBarColor,
        foregroundColor: _appBarForegroundColor,
        title: Text(
          _chapters.isNotEmpty ? _chapters[_currentChapterIndex].title : (widget.novelTitle ?? '小说阅读器'),
          style: TextStyle(
            color: _appBarForegroundColor,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: true,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: _appBarForegroundColor),
          onPressed: _onBackButtonPressed,
        ),
        actions: [
          IconButton(
            icon: Icon(_currentThemeMode == ThemeMode.dark ? Icons.dark_mode : Icons.light_mode),
            color: _appBarForegroundColor,
            onPressed: _onThemeSwitch,
            tooltip: '主题切换',
          ),
        ],
      ),
      body: (_chapters.isEmpty)
          ? const Center(child: CircularProgressIndicator())
          : LayoutBuilder(
              builder: (context, constraints) {
                if (_chapters.isEmpty) {
                  return Center(child: Text(_pages.isNotEmpty ? _pages[0] : '错误: 未加载内容。'));
                }
                if (_pages.isEmpty) {
                  final newPages = _paginateContent(constraints);
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) {
                      setState(() {
                        _pages = newPages;
                        _totalPages = newPages.length;
                        if (_currentPage > _totalPages) {
                          _currentPage = _totalPages;
                        }
                        if (_pageController.hasClients) {
                          _pageController.jumpToPage(_currentPage - 1);
                        }
                      });
                    }
                  });
                  return const Center(child: CircularProgressIndicator());
                }
                return PageView.builder(
                  controller: _pageController,
                  itemCount: _totalPages,
                  itemBuilder: (context, index) {
                    return RawScrollbar(
                      thumbVisibility: true,
                      trackVisibility: true,
                      thickness: 4.0,
                      radius: const Radius.circular(10.0),
                      interactive: true,
                      thumbColor: Colors.lightBlueAccent,
                      child: SingleChildScrollView(
                        padding: EdgeInsets.all(_kPadding),
                        child: Text(
                          _pages[index],
                          style: TextStyle(fontSize: _fontSize, color: _textColor),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
      bottomNavigationBar: BottomAppBar(
        color: _bottomBarColor,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              IconButton(
                icon: const Icon(Icons.arrow_back_ios),
                color: _bottomBarForegroundColor,
                onPressed: _onPreviousPage,
                tooltip: '上一页',
                padding: EdgeInsets.zero,
                iconSize: 20.0,
              ),
              IconButton(
                icon: Icon(_isCollected ? Icons.favorite : Icons.favorite_border),
                color: _bottomBarForegroundColor,
                onPressed: _onCollect,
                tooltip: '收藏',
                padding: EdgeInsets.zero,
                iconSize: 20.0,
              ),
              IconButton(
                icon: const Icon(Icons.bookmark_add),
                color: _bottomBarForegroundColor,
                onPressed: _onAddBookmark,
                tooltip: '添加书签',
                padding: EdgeInsets.zero,
                iconSize: 20.0,
              ),
              IconButton(
                icon: Icon(_isReadingAloud ? Icons.stop_circle_outlined : Icons.volume_up),
                color: _bottomBarForegroundColor,
                onPressed: _onReadAloud,
                tooltip: '语音朗读',
                padding: EdgeInsets.zero,
                iconSize: 20.0,
              ),
              IconButton(
                icon: const Icon(Icons.format_size),
                color: _bottomBarForegroundColor,
                onPressed: _onFontSizeChange,
                tooltip: '字号',
                padding: EdgeInsets.zero,
                iconSize: 20.0,
              ),
              IconButton(
                icon: const Icon(Icons.bookmark_remove),
                color: _bottomBarForegroundColor,
                onPressed: _onRemoveBookmark,
                tooltip: '移除书签',
                padding: EdgeInsets.zero,
                iconSize: 20.0,
              ),
              Flexible(
                fit: FlexFit.loose,
                child: Center(
                  child: Text(
                    '$_currentPage / $_totalPages',
                    style: TextStyle(color: _bottomBarForegroundColor, fontSize: 16),
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.arrow_forward_ios),
                color: _bottomBarForegroundColor,
                onPressed: _onNextPage,
                tooltip: '下一页',
                padding: EdgeInsets.zero,
                iconSize: 20.0,
              ),
            ],
          ),
        ),
      ),
    );
  }
}