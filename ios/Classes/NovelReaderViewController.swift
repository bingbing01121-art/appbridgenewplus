import UIKit
import Flutter

//
//  NovelReaderViewController.swift
//  appbridgenewplus
//
//  Created by Appbridgenew on 2024/7/1.
//  此文件是小说阅读器的 UIViewController，用于演示通过 AppBridge 插件与 Flutter 进行交互。
//  它模拟了小说内容的显示、收藏、翻页、字体调整、主题切换、添加书签、更新进度、TTS 功能和错误模拟，并通过事件与 Flutter 通信。
//

class NovelReaderViewController: UIViewController {

    var novelId: String?
    var novelUrl: String?
    var novelTitle: String?

    // 模拟状态
    private var isFavorite = false
    private var currentPage = 1
    private var currentChapter = 1
    private var currentFontSize = 16
    private var currentTheme = "light"
    private var isTtsOn = false

    // UI 元素
    private var infoLabel: UILabel!
    private var contentTextView: UITextView!
    private var toggleFavButton: UIButton!
    private var nextPageButton: UIButton!
    private var changeFontButton: UIButton!
    private var changeThemeButton: UIButton!
    private var addBookmarkButton: UIButton!
    private var updateProgressButton: UIButton!
    private var ttsToggleButton: UIButton!
    private var simulateErrorButton: UIButton!

    override func viewDidLoad() {
        super.viewDidLoad()
        self.view.backgroundColor = .white // 默认背景

        // Retrieve data from properties
        print("NovelReaderViewController 已加载，ID: \(novelId ?? "N/A"), URL: \(novelUrl ?? "N/A"), 标题: \(novelTitle ?? "N/A")")

        setupUI()
        setupClickListeners()
        
        self.title = novelTitle ?? "小说阅读器"
        navigationItem.leftBarButtonItem = UIBarButtonItem(title: "返回", style: .plain, target: self, action: #selector(closeTapped))
        
        // 发送 book.ready 事件
        AppbridgenewPlugin.sendEvent(eventName: "book.ready", payload: ["id": novelId ?? ""])
    }

    @objc private func closeTapped() {
        self.dismiss(animated: true, completion: nil)
    }

    private func setupUI() {
        // 信息标签
        infoLabel = UILabel()
        infoLabel.translatesAutoresizingMaskIntoConstraints = false
        infoLabel.font = UIFont.systemFont(ofSize: 12)
        infoLabel.textColor = .darkGray
        infoLabel.numberOfLines = 0
        infoLabel.text = "ID: \(novelId ?? "N/A")\nURL: \(novelUrl ?? "N/A")\n标题: \(novelTitle ?? "N/A")"
        self.view.addSubview(infoLabel)

        // 按钮网格
        let stackView = UIStackView()
        stackView.translatesAutoresizingMaskIntoConstraints = false
        stackView.axis = .vertical
        stackView.distribution = .fillEqually
        stackView.spacing = 8.0
        self.view.addSubview(stackView)
        
        let gridLayout = UIStackView()
        gridLayout.translatesAutoresizingMaskIntoConstraints = false
        gridLayout.axis = .vertical // 将包含按钮行
        gridLayout.distribution = .fillEqually
        gridLayout.spacing = 8.0
        stackView.addArrangedSubview(gridLayout)

        let row1 = UIStackView()
        row1.axis = .horizontal
        row1.distribution = .fillEqually
        row1.spacing = 8.0
        gridLayout.addArrangedSubview(row1)

        toggleFavButton = UIButton(type: .system)
        // toggleFavButton.setImage(UIImage(systemName: "heart"), for: .normal) // 因 iOS 12.0 兼容性而移除
        toggleFavButton.tintColor = .systemRed
        row1.addArrangedSubview(toggleFavButton)

        nextPageButton = UIButton(type: .system)
        nextPageButton.setTitle("下一页", for: .normal)
        nextPageButton.backgroundColor = .lightGray
        nextPageButton.layer.cornerRadius = 5
        row1.addArrangedSubview(nextPageButton)

        let row2 = UIStackView()
        row2.axis = .horizontal
        row2.distribution = .fillEqually
        row2.spacing = 8.0
        gridLayout.addArrangedSubview(row2)

        changeFontButton = UIButton(type: .system)
        changeFontButton.setTitle("改变字体", for: .normal)
        changeFontButton.backgroundColor = .lightGray
        changeFontButton.layer.cornerRadius = 5
        row2.addArrangedSubview(changeFontButton)

        changeThemeButton = UIButton(type: .system)
        changeThemeButton.setTitle("改变主题", for: .normal)
        changeThemeButton.backgroundColor = .lightGray
        changeThemeButton.layer.cornerRadius = 5
        row2.addArrangedSubview(changeThemeButton)

        let row3 = UIStackView()
        row3.axis = .horizontal
        row3.distribution = .fillEqually
        row3.spacing = 8.0
        gridLayout.addArrangedSubview(row3)

        addBookmarkButton = UIButton(type: .system)
        addBookmarkButton.setTitle("添加书签", for: .normal)
        addBookmarkButton.backgroundColor = .lightGray
        addBookmarkButton.layer.cornerRadius = 5
        row3.addArrangedSubview(addBookmarkButton)

        updateProgressButton = UIButton(type: .system)
        updateProgressButton.setTitle("更新进度", for: .normal)
        updateProgressButton.backgroundColor = .lightGray
        updateProgressButton.layer.cornerRadius = 5
        row3.addArrangedSubview(updateProgressButton)

        let row4 = UIStackView()
        row4.axis = .horizontal
        row4.distribution = .fillEqually
        row4.spacing = 8.0
        gridLayout.addArrangedSubview(row4)
        
        ttsToggleButton = UIButton(type: .system)
        ttsToggleButton.setTitle("切换朗读", for: .normal)
        ttsToggleButton.backgroundColor = .lightGray
        ttsToggleButton.layer.cornerRadius = 5
        row4.addArrangedSubview(ttsToggleButton)

        simulateErrorButton = UIButton(type: .system)
        simulateErrorButton.setTitle("模拟错误", for: .normal)
        simulateErrorButton.backgroundColor = .lightGray
        simulateErrorButton.layer.cornerRadius = 5
        row4.addArrangedSubview(simulateErrorButton)

        // Content Text View
        contentTextView = UITextView()
        contentTextView.translatesAutoresizingMaskIntoConstraints = false
        contentTextView.text = "这是小说内容的占位符。实际内容将根据 URL 加载并显示在此处。这是一个模拟。"
        contentTextView.font = UIFont.systemFont(ofSize: 16)
        contentTextView.backgroundColor = UIColor(white: 0.95, alpha: 1.0)
        contentTextView.layer.cornerRadius = 5
        contentTextView.isEditable = false
        self.view.addSubview(contentTextView)

        // 约束
        NSLayoutConstraint.activate([
            infoLabel.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            infoLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            infoLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),

            stackView.topAnchor.constraint(equalTo: infoLabel.bottomAnchor, constant: 16),
            stackView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            stackView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),

            contentTextView.topAnchor.constraint(equalTo: stackView.bottomAnchor, constant: 16),
            contentTextView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            contentTextView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            contentTextView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -16),
            contentTextView.heightAnchor.constraint(equalToConstant: 200) // 内容的固定高度
        ])
    }
    
    private func setupClickListeners() {
        toggleFavButton.addTarget(self, action: #selector(toggleFavButtonTapped), for: .touchUpInside)
        nextPageButton.addTarget(self, action: #selector(nextPageButtonTapped), for: .touchUpInside)
        changeFontButton.addTarget(self, action: #selector(changeFontButtonTapped), for: .touchUpInside)
        changeThemeButton.addTarget(self, action: #selector(changeThemeButtonTapped), for: .touchUpInside)
        addBookmarkButton.addTarget(self, action: #selector(addBookmarkButtonTapped), for: .touchUpInside)
        updateProgressButton.addTarget(self, action: #selector(updateProgressButtonTapped), for: .touchUpInside)
        ttsToggleButton.addTarget(self, action: #selector(ttsToggleButtonTapped), for: .touchUpInside)
        simulateErrorButton.addTarget(self, action: #selector(simulateErrorButtonTapped), for: .touchUpInside)
    }

    @objc private func toggleFavButtonTapped() {
        self.isFavorite = !self.isFavorite
        let eventName = self.isFavorite ? "book.fav.add" : "book.fav.remove"
        let message = self.isFavorite ? "已收藏" : "已取消收藏"
        self.showToast(message: message)
        
        // 更新标题以提供视觉反馈
        self.toggleFavButton.setTitle(self.isFavorite ? "已收藏" : "收藏", for: .normal)
        
        AppbridgenewPlugin.sendEvent(eventName: eventName, payload: ["id": self.novelId ?? "", "isFavorite": self.isFavorite])
    }

    @objc private func nextPageButtonTapped() {
        self.currentPage += 1
        self.showToast(message: "页面已更改为 \(self.currentPage)")
        AppbridgenewPlugin.sendEvent(eventName: "book.page.change", payload: ["id": self.novelId ?? "", "chapter": self.currentChapter, "page": self.currentPage])
    }

    @objc private func changeFontButtonTapped() {
        self.currentFontSize += 2
        if self.currentFontSize > 24 { self.currentFontSize = 14 } // 字体大小循环
        self.showToast(message: "字体大小已更改为 \(self.currentFontSize)")
        AppbridgenewPlugin.sendEvent(eventName: "book.font.change", payload: ["id": self.novelId ?? "", "size": self.currentFontSize])
    }

    @objc private func changeThemeButtonTapped() {
        self.currentTheme = self.currentTheme == "light" ? "dark" : "light"
        self.showToast(message: "主题已更改为 \(self.currentTheme)")
        AppbridgenewPlugin.sendEvent(eventName: "book.theme.change", payload: ["id": self.novelId ?? "", "theme": self.currentTheme])
        self.view.backgroundColor = (self.currentTheme == "light") ? .white : .darkGray // 视觉反馈
    }

    @objc private func addBookmarkButtonTapped() {
        let bookmarkId = "bookmark_\(Date().timeIntervalSince1970)"
        self.showToast(message: "书签已添加在第 \(self.currentPage) 页")
        AppbridgenewPlugin.sendEvent(eventName: "book.bookmark.add", payload: ["id": self.novelId ?? "", "bookmarkId": bookmarkId, "page": self.currentPage])
    }
    
    @objc private func updateProgressButtonTapped() {
        let progress = (self.currentPage * 100) / 500 // 假设总共 500 页用于模拟
        self.showToast(message: "进度已更新: \(progress)%")
        AppbridgenewPlugin.sendEvent(eventName: "book.progress.update", payload: ["id": self.novelId ?? "", "progress": progress])
    }

    @objc private func ttsToggleButtonTapped() {
        self.isTtsOn = !self.isTtsOn
        let eventName = self.isTtsOn ? "book.tts.start" : "book.tts.stop"
        let message = self.isTtsOn ? "TTS 已启动" : "TTS 已停止"
        self.showToast(message: message)
        AppbridgenewPlugin.sendEvent(eventName: eventName, payload: ["id": self.novelId ?? ""])
    }

    @objc private func simulateErrorButtonTapped() {
        self.showToast(message: "模拟资源错误")
        AppbridgenewPlugin.sendEvent(eventName: "book.error", payload: ["id": self.novelId ?? "", "code": "404", "message": "未找到章节内容"])
    }
    
    // 简单的 iOS 模拟 Toast 消息
    private func showToast(message: String, duration: TimeInterval = 1.5) {
        let toastLabel = UILabel(frame: CGRect(x: self.view.frame.size.width/2 - 100, y: self.view.frame.size.height-100, width: 200, height: 35))
        toastLabel.backgroundColor = UIColor.black.withAlphaComponent(0.6)
        toastLabel.textColor = UIColor.white
        toastLabel.textAlignment = .center
        toastLabel.font = UIFont(name: "Montserrat-Light", size: 12.0)
        toastLabel.text = message
        toastLabel.alpha = 1.0
        toastLabel.layer.cornerRadius = 10;
        toastLabel.clipsToBounds  =  true
        self.view.addSubview(toastLabel)
        UIView.animate(withDuration: duration, delay: 0.1, options: .curveEaseOut, animations: {
            toastLabel.alpha = 0.0
        }, completion: {(isCompleted) in
            toastLabel.removeFromSuperview()
        })
    }
}
