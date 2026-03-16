import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';

/*
 * 漫画阅读器页面
 */
class ComicReaderPage extends StatefulWidget {
  // 漫画内容的 URL
  final String url;

  /*
   * ComicReaderPage 构造函数
   */
  const ComicReaderPage({Key? key, required this.url}) : super(key: key);

  @override
  // 创建状态
  _ComicReaderPageState createState() => _ComicReaderPageState();
}

/*
 * 漫画阅读器页面的状态管理
 */
class _ComicReaderPageState extends State<ComicReaderPage> {
  // 图片 URL 列表
  List<String> _imageUrls = [];
  // 是否正在加载
  bool _isLoading = true;
  // 错误信息
  String _errorMessage = '';

  @override
  void initState() {
    super.initState();
    _loadComicContent();
  }

  /*
   * 加载漫画内容
   */
  Future<void> _loadComicContent() async {
    try {
      final response = await http.get(Uri.parse(widget.url));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['images'] is List) {
          setState(() {
            _imageUrls = List<String>.from(data['images']);
            _isLoading = false;
          });
        } else {
          setState(() {
            _errorMessage = '无效的漫画格式。';
            _isLoading = false;
          });
        }
      } else {
        setState(() {
          _errorMessage = '加载漫画内容失败。';
          _isLoading = false;
        });
      }
    } catch (e) {
      setState(() {
        _errorMessage = '错误: $e';
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('漫画阅读器'),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _errorMessage.isNotEmpty
              ? Center(child: Text(_errorMessage))
              : ListView.builder(
                  itemCount: _imageUrls.length,
                  itemBuilder: (context, index) {
                    return Image.network(_imageUrls[index]);
                  },
                ),
    );
  }
}