import UIKit
import Flutter

//
//  ComicReaderViewController.swift
//  appbridgenewplus
//
//  Created by Appbridgenew on 2024/7/1.
//  此文件是漫画阅读器的 UIViewController，用于演示通过 AppBridge 插件与 Flutter 进行交互。
//  它模拟了漫画内容的显示、收藏、翻页、主题切换、添加书签和错误模拟功能，并通过事件与 Flutter 通信。
//

class ComicReaderViewController: UIViewController {

    var comicId: String?
    var comicUrl: String?
    var comicTitle: String?

    // 模拟状态
    private var isFavorite = false
    private var currentPage = 1
    private var currentTheme = "light"

    // UI 元素
    private var infoLabel: UILabel!
    private var contentTextView: UITextView!
    private var toggleFavButton: UIButton!
    private var nextPageButton: UIButton!
    private var changeThemeButton: UIButton!
    private var addBookmarkButton: UIButton!
    private var simulateErrorButton: UIButton!

    override func viewDidLoad() {
        super.viewDidLoad()
        self.view.backgroundColor = .white // 默认背景

        setupUI()
        setupClickListeners()
        
        self.title = comicTitle ?? "漫画阅读器"
        
        // 发送 comics.ready 事件
        AppbridgenewPlugin.sendEvent(eventName: "comics.ready", payload: ["id": comicId ?? ""])
    }

    private func setupUI() {
        // 信息标签
        infoLabel = UILabel()
        infoLabel.translatesAutoresizingMaskIntoConstraints = false
        infoLabel.font = UIFont.systemFont(ofSize: 12)
        infoLabel.textColor = .darkGray
        infoLabel.numberOfLines = 0
        infoLabel.text = "ID: \(comicId ?? "N/A"), URL: \(comicUrl ?? "N/A"), 标题: \(comicTitle ?? "N/A")"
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
        toggleFavButton.setTitle("切换收藏", for: .normal)
        toggleFavButton.backgroundColor = .lightGray
        toggleFavButton.layer.cornerRadius = 5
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

        changeThemeButton = UIButton(type: .system)
        changeThemeButton.setTitle("改变主题", for: .normal)
        changeThemeButton.backgroundColor = .lightGray
        changeThemeButton.layer.cornerRadius = 5
        row2.addArrangedSubview(changeThemeButton)

        addBookmarkButton = UIButton(type: .system)
        addBookmarkButton.setTitle("添加书签", for: .normal)
        addBookmarkButton.backgroundColor = .lightGray
        addBookmarkButton.layer.cornerRadius = 5
        row2.addArrangedSubview(addBookmarkButton)
        
        let row3 = UIStackView()
        row3.axis = .horizontal
        row3.distribution = .fillEqually
        row3.spacing = 8.0
        gridLayout.addArrangedSubview(row3)

        simulateErrorButton = UIButton(type: .system)
        simulateErrorButton.setTitle("模拟错误", for: .normal)
        simulateErrorButton.backgroundColor = .lightGray
        simulateErrorButton.layer.cornerRadius = 5
        row3.addArrangedSubview(simulateErrorButton)

        // 内容文本视图
        contentTextView = UITextView()
        contentTextView.translatesAutoresizingMaskIntoConstraints = false
        contentTextView.text = "这是漫画内容的占位符。实际内容将根据 URL 加载并显示在此处。这是一个模拟。"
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

        changeThemeButton.addTarget(self, action: #selector(changeThemeButtonTapped), for: .touchUpInside)

        addBookmarkButton.addTarget(self, action: #selector(addBookmarkButtonTapped), for: .touchUpInside)

        simulateErrorButton.addTarget(self, action: #selector(simulateErrorButtonTapped), for: .touchUpInside)
    }

    @objc private func toggleFavButtonTapped() {
        self.isFavorite = !self.isFavorite
        let eventName = self.isFavorite ? "comics.fav.add" : "comics.fav.remove"
        let message = self.isFavorite ? "已添加收藏" : "已移除收藏"
        self.showToast(message: message)
        AppbridgenewPlugin.sendEvent(eventName: eventName, payload: ["id": self.comicId ?? "", "isFavorite": self.isFavorite])
    }

    @objc private func nextPageButtonTapped() {
        self.currentPage += 1
        self.showToast(message: "页面已更改为 \(self.currentPage)")
        AppbridgenewPlugin.sendEvent(eventName: "comics.page.change", payload: ["id": self.comicId ?? "", "page": self.currentPage])
    }

    @objc private func changeThemeButtonTapped() {
        self.currentTheme = self.currentTheme == "light" ? "dark" : "light"
        self.showToast(message: "主题已更改为 \(self.currentTheme)")
        AppbridgenewPlugin.sendEvent(eventName: "comics.theme.change", payload: ["id": self.comicId ?? "", "theme": self.currentTheme])
        self.view.backgroundColor = (self.currentTheme == "light") ? .white : .darkGray // Visual feedback
    }

    @objc private func addBookmarkButtonTapped() {
        let bookmarkId = "comic_bookmark_\(Date().timeIntervalSince1970)"
        self.showToast(message: "书签已添加在第 \(self.currentPage) 页")
        AppbridgenewPlugin.sendEvent(eventName: "comics.bookmark.add", payload: ["id": self.comicId ?? "", "bookmarkId": bookmarkId, "page": self.currentPage])
    }

    @objc private func simulateErrorButtonTapped() {
        self.showToast(message: "模拟资源错误")
        AppbridgenewPlugin.sendEvent(eventName: "comics.error", payload: ["id": self.comicId ?? "", "code": "404", "message": "未找到漫画内容"])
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
