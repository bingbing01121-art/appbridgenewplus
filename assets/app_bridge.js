/**
 * @file app_bridge.js
 * @brief AppBridgeH5 的 JavaScript 桥接文件。
 * 该文件提供了 H5 页面与原生应用之间通过 AppBridge 进行双向通信的接口。
 * H5 页面可以通过 `window.AppBridge` 对象调用原生功能，
 * 同时也能接收来自原生应用发出的事件。
 * 实现了方法调用和事件处理的统一封装。
 */
(function() {
    // 如果 AppBridge 已经存在，则直接返回，避免重复注入
    if (window.AppBridge) {
        return;
    }

    // 用于存储 Promise 响应的回调函数
    const _callbacks = {};
    // 用于存储事件订阅的处理函数
    const eventHandlers = {};

    // 监听来自原生应用的 'message' 事件
    window.addEventListener('message', function(event) {
        const data = event.data;
        if (!data) return;

        // 处理 Promise 响应
        if (data.type === 'bridge_response' && _callbacks[data.messageId]) {
            const { resolve, reject } = _callbacks[data.messageId];
            if (data.response.code === 0) {
                resolve(data.response);
            } else {
                reject(data.response);
            }
            // 清理已处理的回调
            delete _callbacks[data.messageId];
        } 
        // 处理来自原生的事件
        else if (data.type === 'bridge_event') {
            // 为了向后兼容，将事件重新分派为 window 上的 CustomEvent
            // 这允许旧代码继续使用 window.addEventListener('event.name', ...)
            const customEvent = new CustomEvent(data.event, { detail: data.data });
            window.dispatchEvent(customEvent);

            // 同时，调用通过新 AppBridge.events.on API 注册的处理程序
            if (eventHandlers[data.event]) {
                eventHandlers[data.event].forEach(handler => {
                    try {
                        handler(data.data);
                    } catch (e) {
                        console.error(`事件 ${data.event} 的处理程序出错:`, e);
                    }
                });
            }
        }
    });

    /**
     * @brief 调用原生功能的方法。
     * @param {string} method 要调用的原生方法名称 (例如 'core.getVersion')。
     * @param {object} params 传递给原生方法的参数。
     * @returns {Promise<object>} 包含原生方法结果的 Promise。
     */
    function _callNative(method, params) {
        return new Promise((resolve, reject) => {
            // 生成唯一的 messageId 用于追踪响应
            const messageId = Date.now() + '_' + Math.random();
            // 存储 Promise 的 resolve 和 reject 函数以供后续调用
            _callbacks[messageId] = { resolve, reject };
            // 构造要发送给原生端的 JSON 消息
            const message = JSON.stringify({
                method: method,
                params: params || {},
                messageId: messageId
            });
            // 检查 AppBridgeChannel 是否可用，并通过它发送消息
            if (window.AppBridgeChannel && typeof window.AppBridgeChannel.postMessage === 'function') {
                window.AppBridgeChannel.postMessage(message);
            } else {
                // 如果 AppBridgeChannel 不可用，则拒绝 Promise
                reject(new Error('AppBridgeChannel 不可用。'));
            }
        });
    }

    /**
     * @brief 订阅事件的函数。
     * @param {string} eventName 要订阅的事件名称。
     * @param {Function} handler 事件触发时执行的处理函数。
     * @returns {object} 包含 `off` 方法的对象，用于取消订阅。
     */
    function on(eventName, handler) {
        // 如果事件还没有处理程序列表，则创建一个空数组
        if (!eventHandlers[eventName]) {
            eventHandlers[eventName] = [];
        }
        // 将处理程序添加到事件的处理程序列表中
        eventHandlers[eventName].push(handler);

        // 返回一个包含 'off' 方法的对象，用于取消订阅
        return {
            off: function() {
                const index = eventHandlers[eventName].indexOf(handler);
                if (index > -1) {
                    eventHandlers[eventName].splice(index, 1);
                }
            }
        };
    }

    /**
     * @brief 订阅一次性事件的函数。
     * @param {string} eventName 要订阅的事件名称。
     * @param {Function} handler 事件触发时执行的处理函数。
     * @returns {object} 包含 `off` 方法的对象，用于取消订阅。
     */
    function once(eventName, handler) {
        // 使用 'on' 订阅事件，并在触发后自动取消订阅
        const subscription = on(eventName, function(data) {
            handler(data);
            subscription.off();
        });
        return subscription;
    }


    /**
     * @brief 全局 AppBridge 对象，H5 页面通过此对象与原生应用通信。
     * 包含了所有模块的方法。
     */
    window.AppBridge = {
        // 核心模块
        core: {
          getVersion: (params) => _callNative('core.getVersion', params),
          getEnv: (params) => _callNative('core.getEnv', params),
          ready: (params) => _callNative('core.ready', params),
          has: (path) => _callNative('core.has', {path: path}),
          getCapabilities: (params) => _callNative('core.getCapabilities', params),
          setVpn: (params) => _callNative('core.setVpn', params),
          addShortcuts: (params) => _callNative('core.addShortcuts', params),
          appIcon: (params) => _callNative('core.appIcon', params),
        },
        // 事件模块
        events: {
          on: on, // 使用新的 'on' 辅助函数进行事件订阅
          once: once, // 使用新的 'once' 辅助函数进行一次性事件订阅
          emit: (eventName, payload) => _callNative('events.emit', {event: eventName, payload: payload}), // 触发事件
        },
        // 应用模块
        app: {
          getStatus: (params) => _callNative('app.getStatus', params),
          openSettings: (section) => _callNative('app.openSettings', {section: section}),
          exit: (params) => _callNative('app.exit', params),
          minimize: (params) => _callNative('app.minimize', params),
          update: {
            check: (params) => _callNative('app.update.check', params),
            apply: (params) => _callNative('app.update.apply', params),
          }
        },
        // 导航模块
        nav: {
          open: (params) => _callNative('nav.open', params),
          close: (params) => _callNative('nav.close', params),
          replace: (params) => _callNative('nav.replace', params),
          setTitle: (params) => _callNative('nav.setTitle', params),
          setBars: (params) => _callNative('nav.setBars', params),
        },
        // UI 模块
        ui: {
          toast: (params) => _callNative('ui.toast', params),
          alert: (params) => _callNative('ui.alert', params),
          confirm: (params) => _callNative('ui.confirm', params),
          actionSheet: (params) => _callNative('ui.actionSheet', params),
          loading: (params) => _callNative('ui.loading', params),
          haptics: (params) => _callNative('ui.haptics', params),
          safeArea: (params) => _callNative('ui.safeArea', params),
        },
        // 存储模块
        storage: {
          get: (params) => _callNative('storage.get', params),
          set: (params) => _callNative('storage.set', params),
          remove: (params) => _callNative('storage.remove', params),
          clear: (params) => _callNative('storage.clear', params),
          clearAllAppCache: (params) => _callNative('storage.clearAllAppCache', params),
        },
        // 权限模块
        permission: {
          check: (name) => _callNative('permission.check', {name: name}),
          request: (name) => _callNative('permission.request', {name: name}),
          ensure: (name, action) => _callNative('permission.ensure', {name: name, action: action}),
        },
        // 设备模块
        device: {
          getIds: (params) => _callNative('device.getIds', params),
          getInfo: (params) => _callNative('device.getInfo', params),
          getBattery: (params) => _callNative('device.getBattery', params),
          getStorageInfo: (params) => _callNative('device.getStorageInfo', params),
          getMemoryInfo: (params) => _callNative('device.getMemoryInfo', params),
          getCpuInfo: (params) => _callNative('device.getCpuInfo', params),
        },
        // 分享模块
        share: {
          open: (params) => _callNative('share.open', params),
          copyLink: (params) => _callNative('share.copyLink', params),
        },
        // 剪贴板模块
        clipboard: {
          get: (params) => _callNative('clipboard.get', params),
          set: (params) => _callNative('clipboard.set', params),
        },
        // 通知模块
        notifications: {
          check: (params) => _callNative('notifications.check', params),
          request: (params) => _callNative('notifications.request', params),
          showLocal: (params) => _callNative('notifications.showLocal', params),
        },
        // 认证模块
        auth: {
          getToken: (params) => _callNative('auth.getToken', params),
          refreshToken: (params) => _callNative('auth.refreshToken', params),
        },
        // 支付模块
        payment: {
          pay: (params) => _callNative('payment.pay', params),
        },
        // 下载模块
        download: {
          start: (params) => _callNative('download.start', params),
          pause: (params) => _callNative('download.pause', params),
          resume: (params) => _callNative('download.resume', params),
          cancel: (params) => _callNative('download.cancel', params),
          status: (params) => _callNative('download.status', params),
          list: (params) => _callNative('download.list', params),
          m3u8: (params) => _callNative('download.m3u8', params),
          m3u8ToMp4: (params) => _callNative('download.m3u8ToMp4', params),
          m3u8Pause: (params) => _callNative('download.m3u8Pause', params),
          m3u8Resume: (params) => _callNative('download.m3u8Resume', params),
          m3u8Cancel: (params) => _callNative('download.m3u8Cancel', params),
          m3u8Status: (params) => _callNative('download.m3u8Status', params),
          getDefaultDir: (params) => _callNative('download.getDefaultDir', params),
          setDefaultDir: (params) => _callNative('download.setDefaultDir', params),
          getFilePath: (params) => _callNative('download.getFilePath', params),
        },
        // APK 模块
        apk: {
          download: (params) => _callNative('apk.download', params),
          install: (params) => _callNative('apk.install', params),
          open: (params) => _callNative('apk.open', params),
          isInstalled: (params) => _callNative('apk.isInstalled', params),
        },
        // 缓存模块
        cache: {
          getSize: (params) => _callNative('cache.getSize', params),
          clear: (params) => _callNative('cache.clear', params),
        },
        // AppStore 模块 (iOS 专用)
        appstore: {
          open: (params) => _callNative('appstore.open', params),
          search: (params) => _callNative('appstore.search', params),
        },
        // TestFlight 模块 (iOS 专用)
        testflight: {
          open: (params) => _callNative('testflight.open', params),
        },
        // DeepLink 模块
        deeplink: {
          open: (params) => _callNative('deeplink.open', params),
          parse: (params) => _callNative('deeplink.parse', params),
        },
        // LiveActivity 模块 (iOS 专用)
        liveActivity: {
          start: (params) => _callNative('liveActivity.start', params),
          update: (params) => _callNative('liveActivity.update', params),
          stop: (params) => _callNative('liveActivity.stop', params),
        },
        // 视频模块
        video: {
          open: (params) => _callNative('video.open', params),
        },
        // 小说模块
        novel: {
          open: (params) => _callNative('novel.open', params),
        },
        // 漫画模块
        comics: {
          open: (params) => _callNative('comics.open', params),
        },
        // 直播模块
        live: {
          start: (params) => _callNative('live.start', params),
          stop: (params) => _callNative('live.stop', params),
          play: (params) => _callNative('live.play', params),
          pause: (params) => _callNative('live.pause', params),
          showLiveRoleSelection: (params) => _callNative('live.showLiveRoleSelection', params),
        },
        // 帖子模块
        post: {
          open: (params) => _callNative('post.open', params),
        },
        /**
         * @brief 触发 SDK 初始化。
         * 这个函数用于在 AppBridge 桥接完成后，由外部（例如 demo.html）调用，
         * 启动 H5 页面的 SDK 初始化逻辑。
         */
        triggerInitSDK: () => {
          if (typeof window.initSDK === 'function') { // Check if window.initSDK exists
            console.log('AppBridge: Calling window.initSDK() from triggerInitSDK.');
            window.initSDK(); // Call initSDK defined in demo.html
          } else {
            console.warn('AppBridge: window.initSDK() not found. Make sure demo.html defines it.');
            // Fallback: If demo.html doesn't define initSDK, at least try to signal ready
            if (typeof AppBridge !== 'undefined' && typeof AppBridge.core !== 'undefined' && typeof AppBridge.core.ready !== 'undefined') {
                 AppBridge.core.ready();
            } else {
                 console.error('AppBridge: Failed to signal ready via AppBridge.core.ready() fallback.');
            }
          }
        }
    };

    console.log('AppBridge 已完全注入！');
    // 之前的 window.AppBridgeDidInject() 调用已从这里移除。
    // 初始化现在直接由 demo.html 或通过新的 triggerInitSDK 管理。
})();
