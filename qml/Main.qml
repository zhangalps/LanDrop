import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

ApplicationWindow {
    id: root
    width: 960
    height: 640
    minimumWidth: 360
    minimumHeight: 540
    visible: true
    title: "Lanora"

    readonly property bool isDark: platformHelper.themeMode === "dark"
                                   ? true
                                   : (platformHelper.themeMode === "light"
                                      ? false
                                      : (Application.styleHints.colorScheme === Qt.Dark))
    readonly property bool isWide: width >= 760
    property string desktopTab: "chat" // "chat" | "ocr" | "translate" | "settings"

    Theme {
        id: appTheme
        isDark: root.isDark
    }

    color: appTheme.pageBg

    function handleMobileBack() {
        if (remoteDesktop.viewing || remoteDesktop.requesting) {
            if (remoteDesktopLoader.item && remoteDesktopLoader.item.handleBackKey && remoteDesktopLoader.item.handleBackKey()) {
                return true
            }
            remoteDesktop.stopControl()
            return true
        }
        if (incomingDialog.visible || incomingGroupJoinDialog.visible) {
            return true
        }
        if (root.isWide && root.desktopTab !== "chat") {
            root.desktopTab = "chat"
            return true
        }
        if (!root.isWide && mobileStack.depth > 1) {
            mobileStack.pop()
            transferManager.clearActivePeer()
            groupManager.clearActiveGroup()
            return true
        }
        return false
    }

    onVisibilityChanged: function(v) {
        console.log("[MainWin] visibilityChanged ->", v, "visible=", root.visible, "viewing=", remoteDesktop.viewing, "hosting=", remoteDesktop.hosting)
    }

    onClosing: function(close) {
        console.log("[MainWin] onClosing reallyQuit=", root.reallyQuit, "traySupported=", trayIcon.supported, "viewing=", remoteDesktop.viewing, "hosting=", remoteDesktop.hosting)
        if (root.handleMobileBack()) {
            console.log("[MainWin] onClosing handled by handleMobileBack")
            close.accepted = false
            return
        }
        if (platformHelper.isWindows && trayIcon.supported && !root.reallyQuit) {
            close.accepted = false
            console.log("[MainWin] onClosing scheduling hide to tray")
            Qt.callLater(function() {
                console.log("[MainWin] Qt.callLater hide start")
                if (remoteDesktop.viewing || remoteDesktop.requesting) {
                    console.log("[MainWin] stopping remote control before hide")
                    remoteDesktop.stopControl()
                }
                root.hide()
                console.log("[MainWin] root.hide() returned, calling showBalloonOnce")
                trayIcon.showBalloonOnce(qsTr("Lanora 已最小化到托盘"), qsTr("快捷键截图与划词翻译仍在后台运行"))
                console.log("[MainWin] showBalloonOnce returned")
            })
        }
    }

    Shortcut {
        sequences: [StandardKey.Back]
        enabled: !root.isWide && mobileStack.depth > 1
        onActivated: root.handleMobileBack()
    }

    Connections {
        target: transferManager
        function onActivePeerChanged() {
            if (!root.isWide && transferManager.activePeerId.length > 0 && mobileStack.depth === 1) {
                mobileStack.push(mobileChatComponent)
            }
        }
        function onHandshakeRejected(peerId, reason) {
            toastBanner.show(qsTr("对方已拒绝连接"))
        }
        function onConnectionFailed(reason) {
            toastBanner.show(qsTr("连接失败: ") + reason)
        }
    }

    Connections {
        target: groupManager
        function onActiveGroupChanged() {
            if (!root.isWide && groupManager.activeGroupId.length > 0 && mobileStack.depth === 1) {
                mobileStack.push(mobileChatComponent)
            }
        }
        function onGroupNotice(message) {
            toastBanner.show(message)
        }
    }

    Connections {
        target: platformHelper
        function onFilesPicked(urls) {
            if (urls && urls.length > 0) {
                if (groupManager.activeGroupId.length > 0) groupManager.sendFiles(urls)
                else transferManager.sendFiles(urls)
            }
        }
        function onOcrCompleted(success, text, error) {
            root.handleOcrResult(success, text, error)
        }
    }

    Connections {
        target: aiAssistant
        function onScreenshotOcrFinished(ok, text, error) {
            root.handleOcrResult(ok, text, error)
        }
        function onGlobalSelectionTranslateRequested(selectedText) {
            translateDialog.openWithText(selectedText)
        }
        function onGlobalScreenshotRequested() {
            root.startWindowsScreenshot(false)
        }
    }

    function activeChatPaneItem() {
        return root.isWide ? desktopChatPane : mobileStack.currentItem
    }

    property bool screenshotFromChat: false
    property bool screenshotTranslateMode: false
    property bool wasVisibleBeforeScreenshot: true
    property bool reallyQuit: false

    Connections {
        target: trayIcon
        function onShowMainWindowRequested() {
            root.show()
            if (root.visibility === Window.Minimized) root.showNormal()
            root.raise()
            root.requestActivate()
        }
        function onScreenshotRequested() {
            root.startWindowsScreenshot(false)
        }
        function onTranslateRequested() {
            translateDialog.openManual()
        }
        function onQuitRequested() {
            root.reallyQuit = true
            Qt.quit()
        }
    }

    function runImageOcr(url, forTranslate) {
        root.screenshotTranslateMode = (forTranslate === true)
        if (!root.screenshotTranslateMode) {
            ocrResultDialog.openLoading()
        } else {
            toastBanner.show(qsTr("正在识别截图文字并翻译..."))
        }
        if (aiAssistant.ocrEngine === "ollama") {
            aiAssistant.recognizeScreenshotWithOllama(url)
        } else {
            platformHelper.recognizeImageText(url.toString())
        }
    }

    function handleOcrResult(success, text, error) {
        if (root.screenshotTranslateMode) {
            root.screenshotTranslateMode = false
            if (success && text.trim().length > 0) {
                translateDialog.openWithText(text)
            } else {
                toastBanner.show(error && error.length > 0 ? error : qsTr("未识别到可翻译文字"))
            }
            return
        }
        ocrResultDialog.showResult(success, text, error)
    }

    function startWindowsScreenshot(fromChat) {
        if (!platformHelper.isWindows) return
        root.screenshotFromChat = (fromChat === true)
        root.wasVisibleBeforeScreenshot = root.visible
        platformHelper.setQuitOnLastWindowClosed(false)
        platformHelper.setWindowTransitionsDisabled(root, true)
        root.visible = false
        screenshotDelayTimer.restart()
    }

    function restoreWindowAfterScreenshot() {
        platformHelper.setWindowTransitionsDisabled(root, false)
        if (!trayIcon.supported) {
            platformHelper.setQuitOnLastWindowClosed(true)
        }
        if (root.wasVisibleBeforeScreenshot) {
            root.visible = true
            root.raise()
            root.requestActivate()
        }
    }

    // Desktop Wide Layout (Sidebar Rail + Device List + Chat/Settings)
    RowLayout {
        anchors.fill: parent
        spacing: 0
        visible: root.isWide

        DesktopSidebarRail {
            Layout.preferredWidth: 52
            Layout.fillHeight: true
            theme: appTheme
            activeTab: root.desktopTab
            onDevicesRequested: root.desktopTab = "chat"
            onScreenshotRequested: root.startWindowsScreenshot(false)
            onRecordScreenRequested: recordCoordinator.start(false)
            onDocOcrRequested: root.desktopTab = (root.desktopTab === "ocr" ? "chat" : "ocr")
            onTranslateRequested: root.desktopTab = (root.desktopTab === "translate" ? "chat" : "translate")
            onSettingsRequested: root.desktopTab = (root.desktopTab === "settings" ? "chat" : "settings")
        }

        Rectangle {
            Layout.preferredWidth: 1
            Layout.fillHeight: true
            color: appTheme.divider
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            RowLayout {
                anchors.fill: parent
                spacing: 0
                visible: root.desktopTab === "chat"

                DeviceListPane {
                    Layout.preferredWidth: 268
                    Layout.fillHeight: true
                    theme: appTheme
                    showRailControls: true
                    onSettingsRequested: root.desktopTab = "settings"
                    onScreenshotRequested: root.startWindowsScreenshot(false)
                    onRecordScreenRequested: recordCoordinator.start(false)
                }

                Rectangle {
                    Layout.preferredWidth: 1
                    Layout.fillHeight: true
                    color: appTheme.divider
                }

                ChatPane {
                    id: desktopChatPane
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    theme: appTheme
                    showBackButton: false
                    onScreenshotRequested: root.startWindowsScreenshot(true)
                    onRecordScreenRequested: recordCoordinator.start(true)
                    onOcrRequested: function(src) {
                        ocrResultDialog.canInsertToInput = true
                        ocrResultDialog.openLoading()
                        platformHelper.recognizeImageText(src)
                    }
                }
            }

            DocumentOcrPane {
                id: desktopOcrPane
                anchors.fill: parent
                theme: appTheme
                visible: root.desktopTab === "ocr"
                onTranslateTextRequested: function(txt) {
                    root.desktopTab = "translate"
                    desktopTranslatePane.openWithText(txt)
                }
                onToastRequested: function(msg) { toastBanner.show(msg) }
            }

            TranslatePane {
                id: desktopTranslatePane
                anchors.fill: parent
                theme: appTheme
                visible: root.desktopTab === "translate"
                onToastRequested: function(msg) { toastBanner.show(msg) }
            }

            SettingsPane {
                id: desktopSettingsPane
                anchors.fill: parent
                theme: appTheme
                visible: opacity > 0.01
                opacity: root.desktopTab === "settings" ? 1.0 : 0.0
                x: root.desktopTab === "settings" ? 0 : 28
                Behavior on opacity { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }
                Behavior on x { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                onBackRequested: root.desktopTab = "chat"
                onToastRequested: function(msg) { toastBanner.show(msg) }
            }
        }
    }

    // Mobile Single-Pane StackView Layout
    StackView {
        id: mobileStack
        anchors.fill: parent
        visible: !root.isWide
        focus: !root.isWide

        Keys.onReleased: function(event) {
            if (event.key === Qt.Key_Back && root.handleMobileBack()) {
                event.accepted = true
            }
        }

        initialItem: DeviceListPane {
            theme: appTheme
            onSettingsRequested: mobileStack.push(mobileSettingsComponent)
            onScreenshotRequested: root.startWindowsScreenshot(false)
            onRecordScreenRequested: recordCoordinator.start(false)
        }

        pushEnter: Transition {
            ParallelAnimation {
                PropertyAnimation { property: "x"; from: mobileStack.width * 0.28; to: 0; duration: 230; easing.type: Easing.OutCubic }
                PropertyAnimation { property: "opacity"; from: 0.0; to: 1.0; duration: 190; easing.type: Easing.OutQuad }
            }
        }
        pushExit: Transition {
            ParallelAnimation {
                PropertyAnimation { property: "x"; from: 0; to: -mobileStack.width * 0.10; duration: 220; easing.type: Easing.OutCubic }
                PropertyAnimation { property: "opacity"; from: 1.0; to: 0.72; duration: 200 }
            }
        }
        popEnter: Transition {
            ParallelAnimation {
                PropertyAnimation { property: "x"; from: -mobileStack.width * 0.10; to: 0; duration: 220; easing.type: Easing.OutCubic }
                PropertyAnimation { property: "opacity"; from: 0.72; to: 1.0; duration: 200 }
            }
        }
        popExit: Transition {
            ParallelAnimation {
                PropertyAnimation { property: "x"; from: 0; to: mobileStack.width * 0.30; duration: 210; easing.type: Easing.OutCubic }
                PropertyAnimation { property: "opacity"; from: 1.0; to: 0.0; duration: 170 }
            }
        }
    }

    Component {
        id: mobileSettingsComponent
        SettingsPane {
            theme: appTheme
            onBackRequested: {
                if (mobileStack.depth > 1) mobileStack.pop()
            }
            onToastRequested: function(msg) { toastBanner.show(msg) }
        }
    }

    Component {
        id: mobileChatComponent
        ChatPane {
            theme: appTheme
            showBackButton: true
            onScreenshotRequested: root.startWindowsScreenshot(true)
            onRecordScreenRequested: recordCoordinator.start(true)
            onOcrRequested: function(src) {
                ocrResultDialog.canInsertToInput = true
                ocrResultDialog.openLoading()
                platformHelper.recognizeImageText(src)
            }
            onBackRequested: {
                if (mobileStack.depth > 1) mobileStack.pop()
                transferManager.clearActivePeer()
                groupManager.clearActiveGroup()
            }
        }
    }

    ConfirmDialog {
        id: incomingDialog
        theme: appTheme
        isDark: root.isDark
        visible: transferManager.hasIncomingRequest
        headingText: transferManager.incomingPeerName
        bodyText: qsTr("请求建立局域网传输连接")
        rejectLabel: qsTr("拒绝")
        acceptLabel: qsTr("接受")
        onRejectedAction: transferManager.rejectIncomingRequest(transferManager.incomingPeerId)
        onAcceptedAction: transferManager.acceptIncomingRequest(transferManager.incomingPeerId)
    }

    ConfirmDialog {
        id: incomingGroupJoinDialog
        theme: appTheme
        isDark: root.isDark
        visible: !transferManager.hasIncomingRequest && groupManager.hasIncomingJoinRequest
        headingText: groupManager.incomingJoinPeerName
        bodyText: qsTr("请求加入群聊「%1」").arg(groupManager.incomingJoinGroupName)
        rejectLabel: qsTr("拒绝")
        acceptLabel: qsTr("同意")
        onRejectedAction: groupManager.rejectIncomingJoin()
        onAcceptedAction: groupManager.acceptIncomingJoin()
    }

    Rectangle {
        id: toastBanner
        property string message: ""
        function show(msg) {
            message = msg
            toastTimer.restart()
            opacity = 1
        }

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: 20
        height: 36
        width: toastLabel.implicitWidth + 32
        radius: 18
        color: root.isDark ? "#262B34" : "#1E293B"
        opacity: 0
        visible: opacity > 0
        z: 100

        Behavior on opacity { NumberAnimation { duration: 180 } }

        Text {
            id: toastLabel
            anchors.centerIn: parent
            text: toastBanner.message
            color: "#FFFFFF"
            font.pixelSize: 13
        }

        Timer {
            id: toastTimer
            interval: 2200
            onTriggered: toastBanner.opacity = 0
        }
    }

    Timer {
        id: screenshotDelayTimer
        interval: 55
        repeat: false
        onTriggered: {
            var snap = platformHelper.captureScreenSnapshot()
            screenshotOverlay.beginCapture(snap)
        }
    }

    ScreenshotOverlay {
        id: screenshotOverlay
        theme: appTheme
        onImageCaptured: function(url) {
            root.restoreWindowAfterScreenshot()
            if (root.screenshotFromChat) {
                var pane = root.activeChatPaneItem()
                if (pane && pane.appendPastedImage) {
                    pane.appendPastedImage(url)
                    return
                }
            }
            toastBanner.show(qsTr("已复制截图到剪贴板"))
        }
        onOcrRequested: function(url) {
            root.restoreWindowAfterScreenshot()
            ocrResultDialog.canInsertToInput = root.screenshotFromChat
            root.runImageOcr(url, false)
        }
        onTranslateRequested: function(url) {
            root.restoreWindowAfterScreenshot()
            root.runImageOcr(url, true)
        }
        onCopiedToClipboard: {
            root.restoreWindowAfterScreenshot()
            toastBanner.show(qsTr("已复制截图到剪贴板"))
        }
        onCancelled: root.restoreWindowAfterScreenshot()
    }

    OcrResultDialog {
        id: ocrResultDialog
        theme: appTheme
        onInsertTextRequested: function(txt) {
            var pane = root.activeChatPaneItem()
            if (pane && pane.insertInputText) pane.insertInputText(txt)
        }
        onTranslateRequested: function(txt) {
            translateDialog.openWithText(txt)
        }
        onToastRequested: function(msg) { toastBanner.show(msg) }
    }

    TranslateDialog {
        id: translateDialog
        theme: appTheme
        onToastRequested: function(msg) { toastBanner.show(msg) }
    }

    ScreenRecordCoordinator {
        id: recordCoordinator
        theme: appTheme
        canSendToChat: (groupManager.activeGroupId.length > 0 && groupManager.activeGroupIsJoined)
                       || (transferManager.activePeerId.length > 0 && transferManager.activePeerState === 3)
        onHideMainWindowRequested: {
            platformHelper.setQuitOnLastWindowClosed(false)
            platformHelper.setWindowTransitionsDisabled(root, true)
            root.visible = false
        }
        onRestoreMainWindowRequested: root.restoreWindowAfterScreenshot()
        onSendRecordedFileRequested: function(fileUrl) {
            if (groupManager.activeGroupId.length > 0 && groupManager.activeGroupIsJoined)
                groupManager.sendFiles([fileUrl])
            else if (transferManager.activePeerId.length > 0 && transferManager.activePeerState === 3)
                transferManager.sendFiles([fileUrl])
        }
        onToastRequested: function(msg) { toastBanner.show(msg) }
    }

    RemoteRequestDialog {
        id: remoteRequestDialog
        theme: appTheme
    }

    property bool wasFullScreenBeforeRemote: false

    Loader {
        id: remoteDesktopLoader
        anchors.fill: parent
        active: remoteDesktop.viewing || remoteDesktop.requesting
        z: 90
        sourceComponent: Component {
            RemoteDesktopView {
                anchors.fill: parent
                theme: appTheme
                isFullScreen: root.visibility === Window.FullScreen
                onToggleFullScreenRequested: {
                    if (root.visibility === Window.FullScreen) root.showNormal()
                    else root.showFullScreen()
                }
            }
        }
        onActiveChanged: {
            if (!active && root.visibility === Window.FullScreen && !root.wasFullScreenBeforeRemote) {
                root.showNormal()
            } else if (active) {
                root.wasFullScreenBeforeRemote = (root.visibility === Window.FullScreen)
            }
        }
    }

    RemoteHostFloatingBar {
        id: remoteHostFloatingBar
    }

    Connections {
        target: remoteDesktop
        function onStateChanged() {
            if (platformHelper.isWindows && remoteDesktop.hosting && root.visible && root.visibility !== Window.Minimized) {
                Qt.callLater(function() {
                    if (remoteDesktop.hosting && root.visibility !== Window.Minimized) {
                        root.showMinimized()
                    }
                })
            }
        }
        function onIncomingControlRequest(peerId, peerName) {
            if (!root.visible) root.show()
            if (root.visibility === Window.Minimized) root.showNormal()
            root.raise()
            root.requestActivate()
            remoteRequestDialog.openForPeer(peerName)
        }
        function onSessionEnded(reason) {
            if (reason && reason.length > 0) toastBanner.show(reason)
        }
        function onRemoteError(message) {
            if (message && message.length > 0) toastBanner.show(message)
        }
    }
}
