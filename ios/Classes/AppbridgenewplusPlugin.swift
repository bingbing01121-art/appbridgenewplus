//
//  AppbridgenewplusPlugin.swift
//  appbridgenewplus
//  此文件是 Appbridgenewplus Flutter 插件的 iOS 主实现。
//  它负责处理来自 Flutter 的方法调用，并桥接到原生的 iOS 功能。
//  包含事件发送、下载管理、环境信息获取、UI 操作、存储、权限、设备信息、分享、通知、认证支付以及多媒体内容处理等模块。
//

import CommonCrypto
import Foundation
import ffmpegkit
import Flutter
import UIKit
import WebKit
import SystemConfiguration
import Darwin


extension FileManager {
    func allocatedSizeOfDirectory(atUrl url: URL) throws -> UInt64 {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .fileAllocatedSizeKey, .isDirectoryKey]
        let enumerator = enumerator(at: url, includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles, .skipsPackageDescendants])
        
        var totalSize: UInt64 = 0
        if let enumerator = enumerator {
            for case let fileURL as URL in enumerator {
                guard let resourceValues = try? fileURL.resourceValues(forKeys: keys),
                      let isDirectory = resourceValues.isDirectory
                else {
                    continue
                }
                
                if !isDirectory {
                    if let fileSize = resourceValues.fileAllocatedSize {
                        totalSize += UInt64(fileSize)
                    }
                }
            }
        }
        return totalSize
    }
}


// 下载任务结构体
struct DownloadTask {
    let id: String
    let url: String
    var task: URLSessionDownloadTask?
    var status: String = "waiting" // 等待中, 下载中, 已暂停, 已完成, 已失败
    var progress: Int = 0 // 0-100
    var filePath: String?
    var fileName: String?
    var savedDir: String?
    var resumeData: Data?
}

// 下载管理器类
class DownloadManager: NSObject, URLSessionDownloadDelegate {
    static let shared = DownloadManager()
    private var tasks: [String: DownloadTask] = [:]
    private var urlSession: URLSession!
    private var defaultDownloadDirPath: String {
        return UserDefaults.standard.string(forKey: "defaultDownloadDirPath") ??
               FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?.path ?? ""
    }

    // 新增：速度跟踪变量
    private var lastReportedProgressTime: [String: TimeInterval] = [:] // downloadId -> 时间戳
    private var lastReportedProgressBytes: [String: Int64] = [:] // downloadId -> 已写入字节数
    var currentSpeedKbps: [String: Double] = [:] // downloadId -> 计算出的速度 (KB/s)

    override private init() {
        super.init()
        let config = URLSessionConfiguration.background(withIdentifier: "com.example.appbridgenewplus.backgroundDownload")
        urlSession = URLSession(configuration: config, delegate: self, delegateQueue: nil)
    }

    func startDownload(args: [String: Any]?, result: @escaping FlutterResult) {
        guard let urlString = args?["url"] as? String, let url = URL(string: urlString) else {
            result(FlutterError(code: "INVALID_ARGUMENT", message: "缺少 URL 参数。", details: nil))
            return
        }
        let id = args?["id"] as? String ?? UUID().uuidString
        let fileName = args?["fileName"] as? String ?? url.lastPathComponent
        let saveTo = args?["saveTo"] as? String

        let savedDir = saveTo ?? defaultDownloadDirPath
        if !FileManager.default.fileExists(atPath: savedDir) {
            try? FileManager.default.createDirectory(atPath: savedDir, withIntermediateDirectories: true, attributes: nil)
        }
        let filePath = (savedDir as NSString).appendingPathComponent(fileName)


        let task = DownloadTask(id: id, url: urlString, task: nil, filePath: filePath, fileName: fileName, savedDir: savedDir)
        tasks[id] = task

        let downloadTask = urlSession.downloadTask(with: url)
        downloadTask.taskDescription = id // 使用 taskDescription 存储我们的 ID
        tasks[id]?.task = downloadTask // 创建后赋值
        
        downloadTask.resume()
        tasks[id]?.status = "downloading"
        
        result(["id": id, "path": filePath])
    }

    func pauseDownload(args: [String: Any]?, result: @escaping FlutterResult) {
        guard let id = args?["id"] as? String, var task = tasks[id] else {
            result(FlutterError(code: "INVALID_ARGUMENT", message: "缺少 ID 参数。", details: nil))
            return
        }
        task.task?.cancel(byProducingResumeData: { resumeData in
            task.resumeData = resumeData
            task.status = "paused"
            self.tasks[id] = task
            result(true)
        })
    }

    func resumeDownload(args: [String: Any]?, result: @escaping FlutterResult) {
        guard let id = args?["id"] as? String, var task = tasks[id] else {
            result(FlutterError(code: "INVALID_ARGUMENT", message: "缺少 ID 参数。", details: nil))
            return
        }
        guard let resumeData = task.resumeData else {
            result(FlutterError(code: "NO_RESUME_DATA", message: "此下载任务没有找到恢复数据。", details: nil))
            return
        }
        let downloadTask = urlSession.downloadTask(withResumeData: resumeData)
        downloadTask.taskDescription = id
        task.task = downloadTask
        task.resumeData = nil
        task.status = "downloading"
        tasks[id] = task
        downloadTask.resume()
        result(true)
    }

    func cancelDownload(args: [String: Any]?, result: @escaping FlutterResult) {
        guard let id = args?["id"] as? String, let task = tasks[id] else {
            result(FlutterError(code: "INVALID_ARGUMENT", message: "缺少 ID 参数。", details: nil))
            return
        }
        task.task?.cancel()
        tasks.removeValue(forKey: id)
        // 可选：删除部分下载的文件
        if let filePath = task.filePath {
            try? FileManager.default.removeItem(atPath: filePath)
        }
        result(true)
    }

    func getDownloadStatus(args: [String: Any]?, result: @escaping FlutterResult) {
        guard let id = args?["id"] as? String, let task = tasks[id] else {
            result(FlutterError(code: "INVALID_ARGUMENT", message: "缺少 ID 参数。", details: nil))
            return
        }
        result([
            "id": task.id,
            "status": task.status,
            "progress": task.progress,
            "path": task.filePath ?? NSNull(),
            "url": task.url
        ])
    }

    func listDownloads(result: @escaping FlutterResult) {
        let downloadList = tasks.values.map { task -> [String: Any] in
            return [
                "id": task.id,
                "status": task.status,
                "progress": task.progress,
                "path": task.filePath ?? NSNull(),
                "url": task.url
            ]
        }
        result(downloadList)
    }

    func getDefaultDownloadDir(result: @escaping FlutterResult) {
        result(defaultDownloadDirPath)
    }

    func setDefaultDownloadDir(args: [String: Any]?, result: @escaping FlutterResult) {
        guard let path = args?["path"] as? String else {
            result(FlutterError(code: "INVALID_ARGUMENT", message: "缺少路径参数。", details: nil))
            return
        }
        UserDefaults.standard.set(path, forKey: "defaultDownloadDirPath")
        result(true)
    }

    func getDownloadFilePath(args: [String: Any]?, result: @escaping FlutterResult) {
        guard let id = args?["id"] as? String, let task = tasks[id] else {
            result(FlutterError(code: "INVALID_ARGUMENT", message: "缺少 ID 参数。", details: nil))
            return
        }
        result(task.filePath)
    }
    
    // URLSessionDownloadDelegate 方法
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let id = downloadTask.taskDescription, var task = tasks[id] else { return }

        // 将下载的文件移动到永久位置
        let destinationURL = URL(fileURLWithPath: task.filePath!)
        try? FileManager.default.removeItem(at: destinationURL) // 如果文件已存在则移除
        do {
            try FileManager.default.moveItem(at: location, to: destinationURL)
            task.status = "completed"
            task.progress = 100
            tasks[id] = task
            // 通知 Flutter 下载完成
            // AppbridgenewplusPlugin.sendEvent(event: "download.completed", payload: ["id": id, "path": task.filePath!])
            print("ID 为 \(id) 的下载已完成, 路径: \(task.filePath ?? "未知")")
        } catch {
            print("移动 ID 为 \(id) 的下载文件时出错: \(error.localizedDescription)") // 使用 error.localizedDescription
        }
        // 在完成/失败时清理速度跟踪数据
        lastReportedProgressTime.removeValue(forKey: id)
        lastReportedProgressBytes.removeValue(forKey: id)
        currentSpeedKbps.removeValue(forKey: id)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard let id = downloadTask.taskDescription, var task = tasks[id], totalBytesExpectedToWrite > 0 else { return }

        let progress = Int(Double(totalBytesWritten) / Double(totalBytesExpectedToWrite) * 100)
        if progress > task.progress { // 仅当进度发生变化时更新
            task.progress = progress
            tasks[id] = task
            // 通知 Flutter 下载进度
            // AppbridgenewplusPlugin.sendEvent(event: "download.progress", payload: ["id": id, "progress": progress, "totalBytesWritten": totalBytesWritten, "totalBytesExpectedToWrite": totalBytesExpectedToWrite])
            print("下载 ID: \(id), 进度: \(progress)%")
        }

        // 计算并存储速度
        let currentTime = Date().timeIntervalSince1970
        let lastTime = lastReportedProgressTime[id] ?? currentTime
        let lastBytes = lastReportedProgressBytes[id] ?? 0

        let timeDiff = currentTime - lastTime
        let bytesDiff = totalBytesWritten - lastBytes

        if timeDiff > 0 {
            let speed = (Double(bytesDiff) / 1024.0) / timeDiff // KB/s
            currentSpeedKbps[id] = speed
        }

        lastReportedProgressTime[id] = currentTime
        lastReportedProgressBytes[id] = totalBytesWritten
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let id = task.taskDescription, var downloadTask = tasks[id] else { return }

        if let error = error {
            downloadTask.status = "failed"
            // 如果错误是由于取消或中断引起的，则处理恢复数据
            if let resumeData = (error as NSError).userInfo[NSURLSessionDownloadTaskResumeData] as? Data {
                downloadTask.resumeData = resumeData
            }
            // AppbridgenewplusPlugin.sendEvent(event: "download.failed", payload: ["id": id, "error": error.localizedDescription]) // 通知 Flutter 下载失败
            print("下载 ID: \(id) 失败，错误: \(error.localizedDescription)")
        } else if downloadTask.status != "completed" { // 如果没有错误但未完成（例如，明确取消）
            downloadTask.status = "failed" // 或者，如果明确取消，则为 'cancelled'
        }
        tasks[id] = downloadTask
        // 在完成/失败时清理速度跟踪数据
        lastReportedProgressTime.removeValue(forKey: id)
        lastReportedProgressBytes.removeValue(forKey: id)
        currentSpeedKbps.removeValue(forKey: id)
    }
}

public class AppbridgenewplusPlugin: NSObject, FlutterPlugin {
    // 静态通道，允许从原生 iOS 代码的任何位置发送事件
    static var channel: FlutterMethodChannel? 

    // 新增：用于 M3U8 下载进度计算的跟踪变量（按视频 ID）
    private var lastLogTimeMs: [String: Int64] = [:] // videoId -> last log timestamp
    private var lastLogSizeInBytes: [String: Int64] = [:] // videoId -> last reported size
    private var lastReportedSpeedKbps: [String: Double] = [:] // videoId -> last calculated speed

    private let availableMethods: [String] = [
        "core.getVersion",
        "core.getEnv",
        "core.ready",
        "core.has",
        "core.getCapabilities",
        "core.setVpn",
        "core.addShortcuts",
        "core.appIcon",
        "app.getStatus",
        "app.openSettings",
        "app.exit",
        "app.minimize",
        "app.update.check",
        "app.update.apply",
        "nav.open",
        "nav.close",
        "nav.replace",
        "nav.setTitle",
        "nav.setBars",
        "ui.toast",
        "ui.alert",
        "ui.confirm",
        "ui.actionSheet",
        "ui.loading",
        "ui.haptics",
        "ui.safeArea",
        "storage.get",
        "storage.set",
        "storage.remove",
        "storage.clear",
        "permission.check",
        "permission.request",
        "permission.ensure",
        "device.getIds",
        "device.getInfo",
        "device.getBattery",
        "device.getStorageInfo",
        "device.getMemoryInfo",
        "device.getCpuInfo",
        "share.open",
        "share.copyLink",
        "clipboard.get",
        "clipboard.set",
        "notifications.showLocal",
        "auth.getToken",
        "auth.refreshToken",
        "payment.pay",
        "download.start",
        "download.pause",
        "download.resume",
        "download.cancel",
        "download.status",
        "download.list",
        "m3u8Download", // 已更正方法名以匹配 Flutter
        "download.getDefaultDir",
        "download.setDefaultDir",
        "download.getFilePath",
        "checkM3u8CacheStatus", // 新增
        "apk.download",
        "apk.install",
        "apk.open",
        "apk.isInstalled",
        "cache.getSize",
        "cache.clear",
        "appstore.open",
        "appstore.search",
        "testflight.open",
        "deeplink.open",
        "deeplink.parse",
        "initLiveStream",
        "startLiveStream",
        "stopLiveStream",
        "startLiveActivity",
        "updateLiveActivity",
        "stopLiveActivity"
        ]

    public static func register(with registrar: FlutterPluginRegistrar) {
        let instanceChannel = FlutterMethodChannel(name: "com.example.appbridgenewplus/app", binaryMessenger: registrar.messenger()) // 已更新的 MethodChannel 名称
        AppbridgenewplusPlugin.channel = instanceChannel // 存储通道实例
        let instance = AppbridgenewplusPlugin()
        registrar.addMethodCallDelegate(instance, channel: instanceChannel)
        // Enable battery monitoring as soon as the plugin is registered
        UIDevice.current.isBatteryMonitoringEnabled = true // 插件注册后立即启用电池监控 // 插件注册后立即启用电池监控
    }

    // 辅助方法，用于向 Flutter 发送事件
    static func sendEvent(eventName: String, payload: [String: Any]) {
        DispatchQueue.main.async {
            AppbridgenewplusPlugin.channel?.invokeMethod("emitEvent", arguments: ["eventName": eventName, "payload": payload])
        }
    }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "getPlatformVersion":
      result("iOS " + UIDevice.current.systemVersion)
    case "getEnv":
        handleGetEnv(result: result)
    case "isVpnEnabled":
        result(getIsVpnActive())
    case "isNetworkRestricted":
        result(false)
    case "permission.requestNotifications":
        handleRequestNotificationPermission(result: result)
    case "hasMethod":
        let args = call.arguments as? [String: Any]
        let path = args?["path"] as? String
        handleHasMethod(path: path, result: result)
    case "getCapabilities":
        handleGetCapabilities(result: result)
    case "getStatus":
        handleGetStatus(result: result)
    case "setAppIcon":
        guard UIApplication.shared.supportsAlternateIcons else {
            result(FlutterError(code: "UNSUPPORTED", message: "Alternate icons are not supported on this device.", details: nil))
            return
        }

        let args = call.arguments as? [String: Any]
        let styleId = args?["styleId"] as? String

        let iconName: String?
        if styleId == "blue" { // Assuming you have AppIcon-Blue declared in Info.plist
            iconName = "AppIcon-Blue"
        } else if styleId == "red" { // Assuming you have AppIcon-Red declared in Info.plist
            iconName = "AppIcon-Red"
        } else if styleId == "festival" {
            iconName = "FestivalIcon"
        } else { // Use nil to reset to default icon
            iconName = nil
        }

        UIApplication.shared.setAlternateIconName(iconName) { error in
            if let error = error {
                print("Failed to set alternate icon: \(error.localizedDescription)")
                result(FlutterError(code: "ERROR", message: "Failed to set alternate icon: \(error.localizedDescription)", details: nil))
            } else {
                result(true)
            }
        }
    case "addShortcuts":
        result(FlutterError(code: "UNSUPPORTED", message: "IOS版不支持该功能", details: nil))
    case "openSystemSettings":
        handleOpenSystemSettings(call: call, result: result)
    case "exitApp":
        exit(0)
    case "minimizeApp":
        UIControl().sendAction(#selector(URLSessionTask.suspend), to: UIApplication.shared, for: nil)
        result(true)
    case "initLiveStream":
        DispatchQueue.main.async {
            UIApplication.shared.isIdleTimerDisabled = true
        }
        result(["status": "initialized"])
    case "startLiveStream":
        DispatchQueue.main.async {
            UIApplication.shared.isIdleTimerDisabled = true
        }
        result(true)
    case "stopLiveStream":
        DispatchQueue.main.async {
            UIApplication.shared.isIdleTimerDisabled = false
        }
        result(true)
    case "startLiveActivity":
        print("Live Activity: 启动实况请求。由于缺少扩展，暂不支持 UI 展示。")
        result(["status": "success", "id": "placeholder_activity_id"])
    case "updateLiveActivity":
        result(["status": "success"])
    case "stopLiveActivity":
        result(["status": "success"])
    case "clearCache":
        let args = call.arguments as? [String: Any]
        let type = args?["type"] as? String
        handleClearCache(type: type, result: result)
    case "checkUpdate":
        handleCheckUpdate(result: result)
    case "applyUpdate":
        handleApplyUpdate(call: call, result: result)
    case "setTitle":
        let args = call.arguments as? [String: Any]
        let title = args?["title"] as? String
        let subtitle = args?["subtitle"] as? String
        handleSetTitle(title: title, subtitle: subtitle, result: result)
    case "setBars":
        let args = call.arguments as? [String: Any]
        let hidden = args?["hidden"] as? Bool
        let color = args?["color"] as? String
        let style = args?["style"] as? String
        handleSetBars(hidden: hidden, color: color, style: style, result: result)
    case "setVpn": // 现有 setVpn 逻辑
        if let url = URL(string: "App-Prefs:root=General&path=VPN") {
            if UIApplication.shared.canOpenURL(url) {
                UIApplication.shared.open(url, options: [:], completionHandler: nil)
                result(true)
            } else {
                result(FlutterError(code: "UNAVAILABLE", message: "无法打开 VPN 设置", details: nil))
            }
        } else {
            result(FlutterError(code: "INVALID_URL", message: "VPN 设置的 URL 无效", details: nil))
        }
    case "getIds", "getInstallationIds":
        let uuid = UIDevice.current.identifierForVendor?.uuidString
        let ids = ["uuid": uuid, "deviceId": uuid]
        result(ids)
    case "getStorageInfo":
        handleGetStorageInfo(result: result)
    case "getMemoryInfo":
        handleGetMemoryInfo(result: result)
    case "getCpuInfo":
        handleGetCpuInfo(result: result)
    case "getBattery":
        handleGetBatteryInfo(result: result)
    case "getToken":
        handleGetToken(result: result)
    case "refreshToken":
        handleRefreshToken(result: result)
    case "pay", "makePayment":
        let args = call.arguments as? [String: Any]
        let productId = args?["productId"] as? String
        let payType = args?["payType"] as? String
        let paymentDetails = args?["paymentDetails"] as? [String: Any]
        handleMakePayment(productId: productId, payType: payType, paymentDetails: paymentDetails, result: result)
    case "getDownloadSpeed":
        let args = call.arguments as? [String: Any]
        let id = args?["id"] as? String
        handleGetDownloadSpeed(id: id, result: result)
    case "download.start":
        let args = call.arguments as? [String: Any]
        DownloadManager.shared.startDownload(args: args, result: result)
    case "download.pause":
        let args = call.arguments as? [String: Any]
        DownloadManager.shared.pauseDownload(args: args, result: result)
    case "download.resume":
        let args = call.arguments as? [String: Any]
        DownloadManager.shared.resumeDownload(args: args, result: result)
    case "download.cancel":
        let args = call.arguments as? [String: Any]
        DownloadManager.shared.cancelDownload(args: args, result: result)
    case "download.status":
        let args = call.arguments as? [String: Any]
        DownloadManager.shared.getDownloadStatus(args: args, result: result)
    case "download.list":
        DownloadManager.shared.listDownloads(result: result)
    case "download.getDefaultDir":
        DownloadManager.shared.getDefaultDownloadDir(result: result)
    case "download.setDefaultDir":
        let args = call.arguments as? [String: Any]
        DownloadManager.shared.setDefaultDownloadDir(args: args, result: result)
    case "download.getFilePath":
        let args = call.arguments as? [String: Any]
        DownloadManager.shared.getDownloadFilePath(args: args, result: result)
    case "m3u8Download":
        handleDownloadM3u8(call: call, result: result)
    case "checkM3u8CacheStatus":
        let args = call.arguments as? [String: Any]
        let url = args?["url"] as? String
        handleCheckM3u8CacheStatus(url: url, result: result)
    case "installApk":
        result(FlutterError(code: "UNSUPPORTED", message: "iOS 不支持安装 APK。", details: nil))
    case "openApp":
        result(FlutterError(code: "UNSUPPORTED", message: "iOS 不支持通过包名打开应用。请改用 deeplink.open。", details: nil))
    case "isAppInstalled":
        result(FlutterError(code: "UNSUPPORTED", message: "iOS 不支持通过包名检查应用安装。", details: nil))
    case "openDeepLink":
        let args = call.arguments as? [String: Any]
        let url = args?["url"] as? String
        handleOpenDeepLink(url: url, result: result)
    case "parseDeepLink":
        let args = call.arguments as? [String: Any]
        let url = args?["url"] as? String
        handleParseDeepLink(url: url, result: result)
    case "clearWebViewData":
        clearWebViewData(result: result)
    case "getWebViewCacheSize":
        handleGetWebViewCacheSize(result: result)
    case "getImageCacheSize":
        handleGetImageCacheSize(result: result)
    case "clearImageCache":
        handleClearImageCache(result: result)
    case "isLowMemory":
        handleIsLowMemory(result: result)
    case "events.emit":
        let args = call.arguments as? [String: Any]
        let event = args?["event"] as? String
        let payload = args?["payload"] as? [String: Any]
        print("H5 发送的事件: \(event ?? ""), Payload: \(payload ?? [:])")
        result(true)
    case "video.open":
        handleOpenContent(call: call, result: result)
    case "novel.open":
        if let channel = AppbridgenewplusPlugin.channel {
            channel.invokeMethod("openNovelPage", arguments: call.arguments)
            result(["status": "已转发至 Flutter", "id": (call.arguments as? [String: Any])?["id"]])
        } else {
            result(FlutterError(code: "UNAVAILABLE", message: "通道不可用", details: nil))
        }
    case "comics.open":
        guard let args = call.arguments as? [String: Any] else {
            result(FlutterError(code: "INVALID_ARGUMENT", message: "comics.open 需要参数。", details: nil))
            return
        }
        let comicId = args["id"] as? String
        let comicUrl = args["url"] as? String
        let comicTitle = args["title"] as? String 

        DispatchQueue.main.async {
            if let rootViewController = UIApplication.shared.keyWindow?.rootViewController {
                let comicReaderVC = ComicReaderViewController()
                comicReaderVC.comicId = comicId
                comicReaderVC.comicUrl = comicUrl
                comicReaderVC.comicTitle = comicTitle
                
                let navController = UINavigationController(rootViewController: comicReaderVC)
                rootViewController.present(navController, animated: true) {
                    result(["status": "已启动", "id": comicId ?? ""])
                }
            } else {
                result(FlutterError(code: "UNAVAILABLE", message: "没有可用的根视图控制器。", details: nil))
            }
        }
    case "post.open":
        handleOpenContent(call: call, result: result)
    default:
      result(FlutterMethodNotImplemented)
    }
  } // public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) 结束


    // MARK: - 私有辅助函数 (这些现在确实是类中的顶级函数)
    // 注意: Live Activity 函数现在假定 iOS 16.1+ 可用，因为检查是在调用点进行的。


    private func handleRequestNotificationPermission(result: @escaping FlutterResult) {
        if #available(iOS 10.0, *) {
            let center = UNUserNotificationCenter.current()
            center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, error in
                if let error = error {
                    result(FlutterError(code: "PERMISSION_ERROR", message: error.localizedDescription, details: nil))
                } else {
                    result(granted)
                }
            }
        } else {
            result(true)
        }
    }

    private func handleIsLowMemory(result: @escaping FlutterResult) {
      result(ProcessInfo.processInfo.isLowPowerModeEnabled)
    }

    private func handleGetWebViewCacheSize(result: @escaping FlutterResult) {
        WKWebsiteDataStore.default().fetchDataRecords(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes()) { records in
            var totalSize: UInt64 = 0
            for _ in records {
                // 这只是一个近似值。WKWebsiteDataRecord 不直接暴露大小。
                // 如果需要精确大小，我们需要检查 Caches/WebKit 中的实际文件。
            }
            // 为了获得更真实的值，如果已知相关目录，我们可以对其大小进行求和
            let cachePath = NSSearchPathForDirectoriesInDomains(.cachesDirectory, .userDomainMask, true).first!
            let webKitCachePath = (cachePath as NSString).appendingPathComponent("WebKit")
            let webKitCacheDir = URL(fileURLWithPath: webKitCachePath)

            totalSize += (try? FileManager.default.allocatedSizeOfDirectory(atUrl: webKitCacheDir)) ?? 0

            result(totalSize)
        }
    }

    private func handleGetImageCacheSize(result: @escaping FlutterResult) {
        // 这是一个占位符。一个适当的实现需要了解
        // 所使用的图片缓存库 (例如，Kingfisher, SDWebImage, Glide for Flutter image caches)
        // 及其缓存位置。目前，我们可以返回一个通用图片缓存目录的大小
        // 或一个简化的估计值。
        let cachePath = NSSearchPathForDirectoriesInDomains(.cachesDirectory, .userDomainMask, true).first!
        let imageCacheDir = URL(fileURLWithPath: (cachePath as NSString).appendingPathComponent("ImageCache")) // 常见模式
        
        let totalSize = (try? FileManager.default.allocatedSizeOfDirectory(atUrl: imageCacheDir)) ?? 0
        result(totalSize)
    }

    private func handleClearImageCache(result: @escaping FlutterResult) {
        let cachePath = NSSearchPathForDirectoriesInDomains(.cachesDirectory, .userDomainMask, true).first!
        let imageCacheDir = URL(fileURLWithPath: (cachePath as NSString).appendingPathComponent("ImageCache"))
        
        do {
            if FileManager.default.fileExists(atPath: imageCacheDir.path) {
                try FileManager.default.removeItem(at: imageCacheDir)
                result(true)
            } else {
                result(true) // 已清除或从未存在
            }
        } catch {
            result(FlutterError(code: "CACHE_ERROR", message: "清除图片缓存失败: \(error.localizedDescription)", details: nil))
        }
    }

    private func clearWebViewData(result: @escaping FlutterResult) {
        let websiteDataTypes = WKWebsiteDataStore.allWebsiteDataTypes()
        let date = Date(timeIntervalSince1970: 0) // 清除自 epoch 以来的所有数据

        WKWebsiteDataStore.default().removeData(ofTypes: websiteDataTypes, modifiedSince: date) {
            print("WKWebsiteDataStore 清理成功。")
            result(true)
        }
    }

    private func handleGetEnv(result: @escaping FlutterResult) {
        let isVpnConnected = getIsVpnActive()
        
        var networkType: String {
            guard let reachability = SCNetworkReachabilityCreateWithName(nil, "www.apple.com") else { return "none" }
            var flags = SCNetworkReachabilityFlags()
            SCNetworkReachabilityGetFlags(reachability, &flags)

            if flags.contains(.isWWAN) {
                return "cellular"
            } else if flags.contains(.reachable) {
                return "wifi"
            } else {
                return "none"
            }
        }

        let isDebugBuild = { 
            #if DEBUG
            return true
            #else
            return false
            #endif
        }()

        let buildTypeString = { 
            #if DEBUG
            return "debug"
            #else
            return "release"
            #endif
        }()

        let env: [String: Any?] = [
            "env": "prod", // 这应该根据构建类型配置
            "channel": "AppStore", // 这应该被配置
            "region": { 
                if #available(iOS 16.0, *) {
                    return Locale.current.region?.identifier
                } else {
                    return nil
                }
            }(),
            "lang": { 
                if #available(iOS 16.0, *) {
                    return Locale.current.language.languageCode?.identifier
                } else {
                    return Locale.current.languageCode // 针对旧版 iOS 的备用方案
                }
            }(),
            "timezone": TimeZone.current.identifier,
            "networkType": networkType,
            "isDebug": isDebugBuild,
            "isEmulator": UIDevice.current.name.hasSuffix("Simulator"),
            "buildType": buildTypeString,
            "commitHash": nil,
            "featureFlags": [],
            "appId": Bundle.main.bundleIdentifier,
            "foreground": UIApplication.shared.applicationState == .active,
            "powerSave": ProcessInfo.processInfo.isLowPowerModeEnabled,
            "vpnEnabled": getIsVpnActive(), // 使用新的辅助函数 getIsVpnActive()
            "networkRestricted": true // 临时设置为 true 用于调试。应为 false。
        ]
        result(env)
    }

    private func handleHasMethod(path: String?, result: @escaping FlutterResult) {
        guard let path = path else {
            result(FlutterError(code: "INVALID_ARGUMENT", message: "缺少 path 参数。", details: nil))
            return
        }
        result(availableMethods.contains(path))
    }

    private func handleGetCapabilities(result: @escaping FlutterResult) {
        result(availableMethods)
    }

    private func handleGetStatus(result: @escaping FlutterResult) {
        let isForeground = UIApplication.shared.applicationState == .active
        let isPowerSaveMode = ProcessInfo.processInfo.isLowPowerModeEnabled
        let isVpn = getIsVpnActive() // 使用新的辅助函数 getIsVpnActive()

        let status: [String: Any] = [
            "foreground": isForeground,
            "powerSave": isPowerSaveMode,
            "vpnEnabled": isVpn,
            "networkRestricted": true // 临时设置为 true 用于调试。应为 false。
        ]
        result(status)
    }

    private func handleCheckUpdate(result: @escaping FlutterResult) {
        // 获取真实的 iOS 应用版本信息
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        
        let updateInfo: [String: Any] = [
            "currentVersion": version,
            "currentBuild": build,
            "platform": "ios"
        ]
        result(updateInfo)
    }

    private func handleApplyUpdate(call: FlutterMethodCall, result: @escaping FlutterResult) {
        let args = call.arguments as? [String: Any]
        // 尝试从参数中获取 url，如果没有，则可以预设一个默认的 AppStore ID 链接
        let urlString = args?["url"] as? String ?? ""
        
        if !urlString.isEmpty, let url = URL(string: urlString) {
            DispatchQueue.main.async {
                if UIApplication.shared.canOpenURL(url) {
                    UIApplication.shared.open(url, options: [:], completionHandler: nil)
                    result(true)
                } else {
                    result(FlutterError(code: "INVALID_URL", message: "无法打开提供的更新链接: \(urlString)", details: nil))
                }
            }
        } else {
            // 如果没有传 URL，可以提示用户或跳转到特定的商店页面
            // 这里建议 H5 侧传入真实的 AppStore 链接
            result(FlutterError(code: "MISSING_ARGUMENT", message: "applyUpdate 在 iOS 上需要 url 参数以跳转 App Store。", details: nil))
        }
    }

    private func handleSetTitle(title: String?, subtitle: String?, result: @escaping FlutterResult) {
        DispatchQueue.main.async {
            if let rootViewController = UIApplication.shared.keyWindow?.rootViewController {
                if let navigationController = rootViewController as? UINavigationController {
                    navigationController.topViewController?.navigationItem.title = title
                    // 设置副标题更为复杂，可能需要自定义标题视图。
                    // 目前，只设置主标题。
                } else if let flutterViewController = rootViewController as? FlutterViewController {
                    flutterViewController.navigationItem.title = title
                }
                result(true)
                return
            }
            result(FlutterError(code: "UNAVAILABLE", message: "找不到根视图控制器", details: nil))
        }
    }

    private func handleSetBars(hidden: Bool?, color: String?, style: String?, result: @escaping FlutterResult) {
        DispatchQueue.main.async {
            if let navigationController = UIApplication.shared.keyWindow?.rootViewController as? UINavigationController {
                if let hidden = hidden {
                    navigationController.setNavigationBarHidden(hidden, animated: true)
                }
                // 设置颜色和样式更为复杂，通常涉及样式化 UINavigationBarAppearance
                // 或设置色调颜色，这需要更高级的原生 UI 操作。
                // 目前，我们只处理隐藏/显示。
            } else if let flutterViewController = UIApplication.shared.keyWindow?.rootViewController as? FlutterViewController {
                // 如果 FlutterViewController 直接是根视图，设置导航栏隐藏可能不直接适用。
                // 这取决于 Flutter 应用的 UI 结构。
                // 为了简化，这部分可能需要更具体的上下文。
                // 如果存在 UINavigationController，我们将继续设置导航栏隐藏。
            }
            result(true)
        }
    }
  
    private func handleOpenDeepLink(url: String?, result: @escaping FlutterResult) {
        guard let urlString = url, let url = URL(string: urlString) else {
            result(FlutterError(code: "INVALID_ARGUMENT", message: "openDeepLink 需要 url 参数。", details: nil))
            return
        }
        if UIApplication.shared.canOpenURL(url) {
            UIApplication.shared.open(url, options: [:], completionHandler: nil)
            result(true)
        } else {
            result(false)
        }
    }

    private func handleParseDeepLink(url: String?, result: @escaping FlutterResult) {
        let targetUrlString = url
        guard let finalUrlString = targetUrlString, let url = URL(string: finalUrlString) else {
            result(FlutterError(code: "DEEPLINK_PARSE_ERROR", message: "未提供用于 DeepLink 解析的 URL。", details: nil))
            return
        }
        var params = [String: String]()
        if let urlComponents = URLComponents(url: url, resolvingAgainstBaseURL: false) {
            urlComponents.queryItems?.forEach { item in
                params[item.name] = item.value ?? ""
            }
        }
        result([
            "originalUrl": finalUrlString,
            "scheme": url.scheme,
            "host": url.host,
            "path": url.path,
            "query": url.query,
            "params": params
        ])
    }

    private func handleDownloadM3u8(call: FlutterMethodCall, result: @escaping FlutterResult) {
        guard let args = call.arguments as? [String: Any],
              let id = args["id"] as? String,
              let url = args["url"] as? String else {
            result(FlutterError(code: "INVALID_ARGUMENT", message: "downloadM3u8 需要 id 和 url 参数。", details: nil))
            return
        }
        let duration = args["duration"] as? Int
        let fileManager = FileManager.default
        guard let moviesDir = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first else {
            result(FlutterError(code: "STORAGE_ERROR", message: "无法访问 Documents 目录。", details: nil))
            return
        }
        let privateOutputPath = moviesDir.appendingPathComponent("\(id).mp4").path
        let finalPath = privateOutputPath
        processVideo(id: id, url: url, finalPath: finalPath, duration: duration, result: result)
    }

    private func processVideo(id: String, url: String, finalPath: String, duration: Int?, result: @escaping FlutterResult) {
        if FileManager.default.fileExists(atPath: finalPath) {
            print("视频文件已存在于 \(finalPath)。跳过下载。")
            self.processThumbnails(id: id, videoPath: finalPath)
            result(["status": "completed", "path": finalPath])
        } else {
            print("未找到视频文件。开始从 \(url) 下载。")
            let ffmpegCommand = "-i \"\(url)\" -c copy -bsf:a aac_adtstoasc -f mp4 -y \"\(finalPath)\""
            
            let logCallback: ((Log?) -> Void) = { [weak self] log in // 弱引用捕获 self
                guard let self = self, let log = log else { return } // 确保 self 和 log 不为 nil
                if let message = log.getMessage(), let totalDuration = duration, totalDuration > 0 {
                    let timeRegexPattern = "time=(\\d{2}:\\d{2}:\\d{2}\\.\\d{2})" // 修复：未终止的字符串文字
                    do {
                        let regex = try NSRegularExpression(pattern: timeRegexPattern, options: [])
                        let matchResultTime = regex.firstMatch(in: message, options: [], range: NSRange(message.startIndex..., in: message))

                        let currentTimeSeconds: Double = {
                            if let match = matchResultTime, match.numberOfRanges > 1 {
                                let timeString = (message as NSString).substring(with: match.range(at: 1))
                                let parts = timeString.split(separator: ":").compactMap { Double($0) }
                                if parts.count == 3 {
                                    return parts[0] * 3600 + parts[1] * 60 + parts[2]
                                }
                            }
                            return 0.0
                        }()


                        var currentSizeInBytes: Int64 = 0
                        if FileManager.default.fileExists(atPath: finalPath) {
                            do {
                                let attributes = try FileManager.default.attributesOfItem(atPath: finalPath)
                                currentSizeInBytes = attributes[.size] as? Int64 ?? 0
                            } catch {
                                print("获取进度文件大小时出错: \(error)")
                            }
                        }

                        let currentLogTimeMs = Int64(Date().timeIntervalSince1970 * 1000)
                        
                        var speedKbps: Double = self.lastReportedSpeedKbps[id] ?? 0.0
                        let lastTimeMs = self.lastLogTimeMs[id] ?? currentLogTimeMs
                        let lastSizeInBytes = self.lastLogSizeInBytes[id] ?? 0
                        let timeDiffSeconds = Double(currentLogTimeMs - lastTimeMs) / 1000.0

                        if timeDiffSeconds > 0.5 && currentSizeInBytes > lastSizeInBytes {
                            let bytesDiff = currentSizeInBytes - lastSizeInBytes
                            speedKbps = Double(bytesDiff) / 1024.0 / timeDiffSeconds
                            self.lastReportedSpeedKbps[id] = speedKbps
                            self.lastLogTimeMs[id] = currentLogTimeMs
                            self.lastLogSizeInBytes[id] = currentSizeInBytes
                        } else if self.lastReportedSpeedKbps[id] == nil {
                            self.lastLogTimeMs[id] = currentLogTimeMs
                            self.lastLogSizeInBytes[id] = currentSizeInBytes // 修复：从 currentLogTimeMs 更正
                        }

                        let progress = Int((currentTimeSeconds / Double(totalDuration)) * 100)
                        let clampedProgress = max(0, min(100, progress))
                        let sizeInMb = Double(currentSizeInBytes) / (1024.0 * 1024.0)
                        let formattedSize = String(format: "%.2f MB", sizeInMb)
                        let formattedSpeed: String
                        if speedKbps >= 1024.0 { formattedSpeed = String(format: "%.2f MB/s", speedKbps / 1024.0) } else if speedKbps > 0 { formattedSpeed = String(format: "%.2f KB/s", speedKbps) } else { formattedSpeed = "0.00 KB/s" }

                        let payload: [String: Any] = ["id": id, "status": "downloading", "progress": clampedProgress, "speed": formattedSpeed, "size": formattedSize, "processed_time": Int(currentTimeSeconds)]
                        DispatchQueue.main.async {
                            AppbridgenewplusPlugin.channel?.invokeMethod("onM3u8DownloadProgress", arguments: payload)
                        }
                    } catch {
                        print("创建正则表达式时出错: \(error)")
                    }
                }
            }

            FFmpegKit.executeAsync(ffmpegCommand, withCompleteCallback: { [weak self] session in // 弱引用捕获 self
                guard let self = self, let session = session else { return } // 确保 self 和 session 不为 nil
                let returnCode = session.getReturnCode() 
            
                var statusString: String
                var errorMessage: String? = nil
                var finalVideoPath: String? = nil
                var finalCachedSizeBytes: Int64 = 0 // 初始化为 0
            
                if returnCode?.isValueSuccess() == true {
                    if FileManager.default.fileExists(atPath: finalPath) {
                        do {
                            let attributes = try FileManager.default.attributesOfItem(atPath: finalPath)
                            finalCachedSizeBytes = attributes[.size] as? Int64 ?? 0
                        } catch {
                            print("获取最终文件大小时出错: \(error)")
                        }
                        
                        if finalCachedSizeBytes > 0 { // 检查文件是否实际包含下载数据
                            statusString = "completed"
                            finalVideoPath = finalPath
                            self.processThumbnails(id: id, videoPath: finalPath) // 在完成时处理缩略图
                        } else { // 即使返回成功代码，如果没有数据也视为失败
                            statusString = "failed" 
                            errorMessage = "M3U8 download reported success but no data was cached."
                            try? FileManager.default.removeItem(atPath: finalPath) // 清理
                        }
                    } else {
                         statusString = "failed" // 即使返回成功代码，文件也未找到
                         errorMessage = "M3U8 download reported success but file not found."
                    }
                } else if let rc = returnCode, ReturnCode.isCancel(rc) { // 修复：正确调用静态 isCancel 方法
                    statusString = "canceled"
                    errorMessage = "M3U8 download was canceled."
                    try? FileManager.default.removeItem(atPath: finalPath) // 清理部分文件
                } else {
                    statusString = "failed"
                    errorMessage = "M3U8 下载失败: \(session.getFailStackTrace() ?? "未知错误")"
                    try? FileManager.default.removeItem(atPath: finalPath) // Clean up partial file
                }
            
                let finalProgress = if (statusString == "completed") { 100 } else { 0 }
                let finalSizeInMb = Double(finalCachedSizeBytes) / (1024.0 * 1024.0)
            
                DispatchQueue.main.async {
                    AppbridgenewplusPlugin.sendEvent(eventName: "onM3u8DownloadProgress", payload: [
                        "id": id,
                        "status": statusString,
                        "progress": finalProgress,
                        "path": finalVideoPath ?? NSNull(),
                        "error": errorMessage ?? NSNull(),
                        "size": String(format: "%.2f MB", finalSizeInMb),
                        "speed": "0.00 KB/s" // 完成时速度为 0
                    ])
                    if statusString == "completed" {
                         result(["status": "completed", "path": finalPath])
                    } else if statusString == "canceled" {
                         result(FlutterError(code: "DOWNLOAD_CANCELED", message: errorMessage, details: nil))
                    } else {
                         result(FlutterError(code: "DOWNLOAD_FAILED", message: errorMessage, details: nil))
                    }
                }
            }, withLogCallback: logCallback, withStatisticsCallback: nil)      }
    }

    private func processThumbnails(id: String, videoPath: String) {
        let fileManager = FileManager.default
        guard let cacheDir = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first else {
            print("错误: 无法访问缓存目录。")
            return
        }

        let thumbnailsDir = cacheDir.appendingPathComponent("m3u8_thumbs_\(id)")
        
        do {
            // 检查目录是否存在且不为空
            if fileManager.fileExists(atPath: thumbnailsDir.path) && (try? fileManager.contentsOfDirectory(atPath: thumbnailsDir.path))?.isEmpty == false {
                print("ID 为 \(id) 的缩略图已存在。跳过生成。")
                let existingThumbnails = try fileManager.contentsOfDirectory(atPath: thumbnailsDir.path)
                    .filter { $0.hasSuffix(".jpg") }
                    .map { thumbnailsDir.appendingPathComponent($0).path }
                
                self.sendThumbnailResultToFlutter(id: id, thumbnails: existingThumbnails, interval: 10, videoPath: videoPath)

            } else {
                // 生成缩略图
                print("正在为 \(id) 生成缩略图...")
                try fileManager.createDirectory(at: thumbnailsDir, withIntermediateDirectories: true, attributes: nil)
                
                let thumbnailIntervalSeconds = 10
                let thumbnailWidth = 160
                let thumbnailHeight = -1
                let thumbnailOutputPattern = thumbnailsDir.appendingPathComponent("thumb_%03d.jpg").path // 修复：无效的转义序列

                let thumbnailCommand = "-i \"\(videoPath)\" -vf \"fps=1/\(thumbnailIntervalSeconds),scale=\(thumbnailWidth):\(thumbnailHeight)\" \"\(thumbnailOutputPattern)\""

                FFmpegKit.executeAsync(thumbnailCommand) { session in
                    guard let session = session, let returnCode = session.getReturnCode() else { return }

                    if returnCode.isValueSuccess() {
                        print("为 \(id) 生成缩略图成功。")
                        do {
                            let generatedThumbnails = try fileManager.contentsOfDirectory(atPath: thumbnailsDir.path)
                                .filter { $0.hasSuffix(".jpg") }
                                .map { thumbnailsDir.appendingPathComponent($0).path }
                            self.sendThumbnailResultToFlutter(id: id, thumbnails: generatedThumbnails, interval: thumbnailIntervalSeconds, videoPath: videoPath)
                        } catch {
                            print("读取生成的缩略图文件时出错: \(error)")
                        }
                    } else {
                        let errorMessage = session.getFailStackTrace() ?? "未知错误"
                        print("缩略图生成失败。错误: " + errorMessage) // Use string concatenation
                    }
                }
            }
        } catch {
            print("缩略图处理过程中发生错误: \(error)")
        }
    }

    private func sendThumbnailResultToFlutter(id: String, thumbnails: [String], interval: Int, videoPath: String) {
        let payload: [String: Any] = [
            "id": id,
            "thumbnails": thumbnails,
            "interval": interval,
            "videoPath": videoPath
        ]
        DispatchQueue.main.async {
            AppbridgenewplusPlugin.channel?.invokeMethod("onM3u8ThumbnailsGenerated", arguments: payload)
        }
    }

    private func handleGetToken(result: @escaping FlutterResult) {
      let tokenData: [String: Any] = [
        "token": "dummy-auth-token-ios-12345-\(Int(Date().timeIntervalSince1970 * 1000))"
      ]
      result(tokenData)
    }

    private func handleRefreshToken(result: @escaping FlutterResult) {
      let tokenData: [String: Any] = [
        "token": "dummy-new-auth-token-ios-67890-\(Int(Date().timeIntervalSince1970 * 1000))",
        "refreshToken": "dummy-new-refresh-token-ios-fghij-\(Int(Date().timeIntervalSince1970 * 1000))",
        "expiresIn": 3600
      ]
      result(tokenData)
    }

    private func handlePay(productId: String?, payType: String?, result: @escaping FlutterResult) {
      if productId == nil || payType == nil {
          result(FlutterError(code: "INVALID_ARGUMENT", message: "productId 和 payType 是必需的。", details: nil))
          return
      }
      let paymentResult: [String: Any] = [
        "orderId": "ios-\(Int(Date().timeIntervalSince1970 * 1000))",
        "status": "success"
      ]
      result(paymentResult)
    }

    private func handleMakePayment(productId: String?, payType: String?, paymentDetails: [String: Any]?, result: @escaping FlutterResult) {
      guard let productId = productId, let payType = payType else {
          result(FlutterError(code: "INVALID_ARGUMENT", message: "productId 和 payType 是必需的。", details: nil))
          return
      }

      // 这是支付的模拟实现
      let paymentResult: [String: Any] = [
        "orderId": "ios-\(Int(Date().timeIntervalSince1970 * 1000))",
        "status": "success", // 或者 "failed", "pending"
        "payType": payType,
        "productId": productId,
        "paymentDetails": paymentDetails ?? [:] // 包含详细信息以供完整性
      ]
      result(paymentResult)
    }

    private func handleGetDownloadSpeed(id: String?, result: @escaping FlutterResult) {
      guard let downloadId = id else {
        result(FlutterError(code: "INVALID_ARGUMENT", message: "获取速度需要下载 ID。", details: nil))
        return
      }

      let speedKbps = DownloadManager.shared.currentSpeedKbps[downloadId] ?? 0.0
      let formattedSpeed: String
      if speedKbps >= 1024.0 {
          formattedSpeed = String(format: "%.2f MB/s", speedKbps / 1024.0)
      } else {
          formattedSpeed = String(format: "%.2f KB/s", speedKbps)
      }
      result(formattedSpeed)
    }

    private func handleGetCpuInfo(result: @escaping FlutterResult) {
      let cores = ProcessInfo.processInfo.processorCount
      var arch = "未知"
      #if arch(arm64)
      arch = "arm64"
      #elseif arch(x86_64)
      arch = "x86_64"
      #endif

      // CPU 频率在 iOS 上无法直接访问
      let frequency = "未知"

      let cpuInfo: [String: Any] = [
          "cores": cores,
          "arch": arch,
          "frequency": frequency
      ]
      result(cpuInfo)
    }

    private func handleGetMemoryInfo(result: @escaping FlutterResult) {
        let totalMemory = ProcessInfo.processInfo.physicalMemory

        var usedMemory: UInt64 = 0
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size) / 4
        let kerr: kern_return_t = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: 1) {
                task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
            }
        }

        if kerr == KERN_SUCCESS {
            usedMemory = info.resident_size
        }

        let availableMemory = totalMemory - usedMemory // 已重命名为 availableMemory

        let memoryInfo: [String: Any] = [
            "totalMemory": Int64(totalMemory), // 更改了键名并转换为 Int64
            "availableMemory": Int64(availableMemory), // 更改了键名并转换为 Int64
            "usedMemory": Int64(usedMemory), // 更改了键名并转换为 Int64
            "lowMemory": ProcessInfo.processInfo.isLowPowerModeEnabled
        ]
        result(memoryInfo)
    }

    private func handleGetStorageInfo(result: @escaping FlutterResult) {
        do {
            let fileURL = URL(fileURLWithPath: NSHomeDirectory())
            let values = try fileURL.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey])
            if let totalCapacity = values.volumeTotalCapacity, let availableCapacity = values.volumeAvailableCapacityForImportantUsage {
                let storageInfo: [String: Any] = [
                    "totalStorage": Int64(totalCapacity),
                    "availableStorage": Int64(availableCapacity)
                ]
                result(storageInfo)
            } else {
                result(FlutterError(code: "STORAGE_ERROR", message: "无法获取存储容量。", details: nil))
            }
        } catch {
            result(FlutterError(code: "STORAGE_ERROR", message: "获取存储信息时出错: \(error)", details: nil))
        }
    }

    private func handleOpenContent(call: FlutterMethodCall, result: @escaping FlutterResult) {
        let args = call.arguments as? [String: Any]
        guard let urlString = args?["url"] as? String, let url = URL(string: urlString) else {
            result(FlutterError(code: "INVALID_ARGUMENT", message: "\(call.method) 需要 URL。", details: nil))
            return
        }
        if UIApplication.shared.canOpenURL(url) {
            UIApplication.shared.open(url, options: [:], completionHandler: nil)
            result(true)
        } else {
            result(FlutterError(code: "OPEN_CONTENT_FAILED", message: "无法打开 URL: \(urlString)", details: nil))
        }
    }
  
    private func getIsVpnActive() -> Bool {
        var ifap: UnsafeMutablePointer<ifaddrs>? = nil
        guard getifaddrs(&ifap) == 0 else { return false }
        guard let firstAddr = ifap else { return false }
  
        for ptr in sequence(first: firstAddr, next: { $0.pointee.ifa_next }) {
            let interface = ptr.pointee
            let name = String(cString: interface.ifa_name)
            if name.hasPrefix("utun") || name.hasPrefix("ppp") || name.hasPrefix("ipsec") {
                freeifaddrs(ifap)
                return true
            }
        }
        freeifaddrs(ifap)
        return false
    }

    // 新增：handleCheckM3u8CacheStatus 函数
    private func handleCheckM3u8CacheStatus(url: String?, result: @escaping FlutterResult) {
        guard let urlString = url else {
            result(FlutterError(code: "INVALID_ARGUMENT", message: "checkM3u8CacheStatus 需要 URL。", details: nil))
            return
        }

        let videoHashId = sha1(urlString) // 使用 SHA1 辅助函数
        
        let fileManager = FileManager.default
        guard let moviesDir = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first else {
            result(FlutterError(code: "STORAGE_ERROR", message: "无法访问 Documents 目录。", details: nil))
            return
        }
        
        let finalPath = moviesDir.appendingPathComponent("\(videoHashId).mp4").path
        let isVideoCached = fileManager.fileExists(atPath: finalPath)

        var thumbnailPaths: [String] = []
        var thumbnailInterval: Int = 0

        if isVideoCached {
            let cacheDir = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first!
            let thumbnailsDir = cacheDir.appendingPathComponent("m3u8_thumbs_\(videoHashId)")

            if fileManager.fileExists(atPath: thumbnailsDir.path) {
                do {
                    let generatedThumbnails = try fileManager.contentsOfDirectory(atPath: thumbnailsDir.path)
                        .filter { $0.hasSuffix(".jpg") }
                        .map { thumbnailsDir.appendingPathComponent($0).path }
                    
                    thumbnailPaths = generatedThumbnails.sorted() // 排序以保持顺序
                    thumbnailInterval = 10 // 假设一个默认间隔，或者需要存储在某处
                } catch {
                    print("读取缓存的缩略图文件时出错: \(error)")
                }
            }
        }
        
        result([
            "isCached": isVideoCached,
            "localPath": isVideoCached ? finalPath : nil,
            "thumbnailPaths": thumbnailPaths,
            "thumbnailInterval": thumbnailInterval
        ])
    }

    // 辅助函数，用于生成 SHA1 哈希值
    private func sha1(_ input: String) -> String {
        let data = Data(input.utf8)
        var digest = [UInt8](repeating: 0, count: Int(CC_SHA1_DIGEST_LENGTH))
        data.withUnsafeBytes {
            _ = CC_SHA1($0.baseAddress, CC_LONG(data.count), &digest)
        }
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    private func handleClearCache(type: String?, result: @escaping FlutterResult) {
        let cacheType = type ?? "all"
        let websiteDataTypes = WKWebsiteDataStore.allWebsiteDataTypes()
        let dateFrom = Date(timeIntervalSince1970: 0)

        switch cacheType {
        case "webview":
            WKWebsiteDataStore.default().removeData(ofTypes: websiteDataTypes, modifiedSince: dateFrom) {
                result(true)
            }
        case "app":
            // 清理应用级别的缓存目录
            let fileManager = FileManager.default
            if let cacheURL = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first {
                if let enumerator = fileManager.enumerator(at: cacheURL, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) {
                    for case let fileURL as URL in enumerator {
                        try? fileManager.removeItem(at: fileURL)
                    }
                }
            }
            result(true)
        case "all":
            WKWebsiteDataStore.default().removeData(ofTypes: websiteDataTypes, modifiedSince: dateFrom) {
                let fileManager = FileManager.default
                let cacheURL = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first!
                let documentsURL = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first!
                let cleanPaths = [cacheURL, documentsURL]
                for rootURL in cleanPaths {
                    if let enumerator = fileManager.enumerator(at: rootURL, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) {
                        for case let fileURL as URL in enumerator {
                            try? fileManager.removeItem(at: fileURL)
                        }
                    }
                }
                result(true)
            }
        default:
            result(FlutterError(code: "INVALID_ARGUMENT", message: "不支持的清理类型: \(cacheType)", details: nil))
        }
    }

    private func handleOpenSystemSettings(call: FlutterMethodCall, result: @escaping FlutterResult) {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            if UIApplication.shared.canOpenURL(url) {
                UIApplication.shared.open(url, options: [:], completionHandler: nil)
                result(true)
            } else {
                result(FlutterError(code: "UNAVAILABLE", message: "无法打开系统设置。", details: nil))
            }
        } else {
            result(FlutterError(code: "INVALID_URL", message: "系统设置 URL 无效。", details: nil))
        }
    }

    private func handleGetBatteryInfo(result: @escaping FlutterResult) {
        let batteryLevel = UIDevice.current.batteryLevel // 如果未启用监控则为 -1.0
        let batteryState = UIDevice.current.batteryState

        var chargingStatus: Bool
        var powerSaveStatus: Bool = ProcessInfo.processInfo.isLowPowerModeEnabled // iOS 特定的低功耗模式

        switch batteryState {
        case .charging:
            chargingStatus = true
        case .full:
            chargingStatus = true // 充满电也意味着它正在充电
        case .unplugged:
            chargingStatus = false
        case .unknown:
            chargingStatus = false // 如果未知则默认为 false
        @unknown default:
            chargingStatus = false // 处理未来情况
        }

        let batteryInfo: [String: Any] = [
            "level": max(0.0, batteryLevel), // 确保如果监控失败，level 不为 -1.0
            "charging": chargingStatus,
            "powerSave": powerSaveStatus
        ]
        result(batteryInfo)
    }
}