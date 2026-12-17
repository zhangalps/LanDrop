import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Dialogs
import QtQuick.Layouts

Rectangle {
    id: chatPane
    required property QtObject theme
    property bool showBackButton: false

    signal backRequested()
    signal screenshotRequested()
    signal recordScreenRequested()
    signal ocrRequested(string pathOrUrl)

    function appendPastedImage(url) { chatInputBar.appendPendingImageUrl(url) }
    function insertInputText(txt) { chatInputBar.insertInputText(txt) }

    readonly property bool isGroupChat: groupManager.activeGroupId.length > 0
    readonly property bool hasActivePeer: isGroupChat || transferManager.activePeerId.length > 0
    readonly property bool isConnected: isGroupChat
                                        ? groupManager.activeGroupIsJoined
                                        : (transferManager.activePeerState === 3)
    readonly property bool isPendingOutgoing: !isGroupChat && transferManager.activePeerState === 1

    gradient: Gradient {
        GradientStop { position: 0.0; color: theme.chatBg }
        GradientStop { position: 1.0; color: theme.chatBgEnd }
    }

    FileDialog {
        id: filePicker
        fileMode: FileDialog.OpenFiles
        onAccepted: {
            if (selectedFiles.length > 0) {
                if (chatPane.isGroupChat) groupManager.sendFiles(selectedFiles)
                else transferManager.sendFiles(selectedFiles)
            }
        }
    }

    Item {
        anchors.fill: parent
        visible: !chatPane.hasActivePeer

        Column {
            anchors.centerIn: parent
            spacing: 12

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 68
                height: 68
                radius: 22
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: chatPane.theme.accent }
                    GradientStop { position: 0.55; color: chatPane.theme.accentMid }
                    GradientStop { position: 1.0; color: chatPane.theme.accentEnd }
                }

                Text {
                    anchors.centerIn: parent
                    text: "L"
                    color: "#FFFFFF"
                    font.pixelSize: 30
                    font.weight: Font.Bold
                }
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "Lanora"
                color: chatPane.theme.textPrimary
                font.pixelSize: 22
                font.weight: Font.DemiBold
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("选择左侧设备或群聊开始传输")
                color: chatPane.theme.textMuted
                font.pixelSize: 13
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0
        visible: chatPane.hasActivePeer

        ChatHeaderBar {
            Layout.fillWidth: true
            theme: chatPane.theme
            showBackButton: chatPane.showBackButton
            isGroupChat: chatPane.isGroupChat
            isConnected: chatPane.isConnected
            isPendingOutgoing: chatPane.isPendingOutgoing
            isGroupHost: groupManager.activeGroupIsHost
            canRemoteControl: !chatPane.isGroupChat && chatPane.isConnected
                              && (transferManager.activePeerPlatform === "windows" || transferManager.activePeerPlatform === "direct")
            speedTesting: transferManager.activePeerSpeedTesting
            avatarSeed: chatPane.isGroupChat ? groupManager.activeGroupId : transferManager.activePeerId
            titleText: chatPane.isGroupChat ? groupManager.activeGroupName : transferManager.activePeerName
            subtitleText: {
                if (chatPane.isGroupChat) {
                    return chatPane.isConnected
                           ? (groupManager.activeGroupMemberCount + qsTr(" 位成员在线"))
                           : qsTr("群聊已断开")
                }
                var st = chatPane.isConnected
                         ? qsTr("已连接")
                         : (chatPane.isPendingOutgoing ? qsTr("等待对方确认...") : qsTr("已断开"))
                return transferManager.activePeerIp.length > 0 ? (st + " · " + transferManager.activePeerIp) : st
            }
            onBackClicked: chatPane.backRequested()
            onMembersClicked: membersDialog.open()
            onRemoteControlClicked: remoteDesktop.requestControl(transferManager.activePeerId, transferManager.activePeerName)
            onSpeedTestClicked: {
                chatToast.show(qsTr("正在双向测速 (32 MB)..."))
                transferManager.startSpeedTest()
            }
            onLeaveOrDisconnectClicked: {
                if (chatPane.isGroupChat) {
                    groupManager.leaveOrDisbandActiveGroup()
                    if (chatPane.showBackButton) chatPane.backRequested()
                } else if (chatPane.isConnected || chatPane.isPendingOutgoing) {
                    transferManager.disconnectPeer(transferManager.activePeerId)
                } else {
                    transferManager.clearActivePeer()
                    if (chatPane.showBackButton) chatPane.backRequested()
                }
            }
        }

        ListView {
            id: messageList
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            model: chatPane.isGroupChat ? groupManager.activeGroupMessageModel : transferManager.activeMessageModel
            spacing: 14
            topMargin: 18; bottomMargin: 18
            leftMargin: 20; rightMargin: 20

            onCountChanged: Qt.callLater(function() {
                if (messageList.count > 0) messageList.positionViewAtEnd()
            })

            onHeightChanged: {
                if (Qt.inputMethod.visible && messageList.count > 0) {
                    Qt.callLater(function() { messageList.positionViewAtEnd() })
                }
            }

            Connections {
                target: Qt.inputMethod
                function onVisibleChanged() {
                    if (Qt.inputMethod.visible && messageList.count > 0) {
                        Qt.callLater(function() { messageList.positionViewAtEnd() })
                    }
                }
            }

            delegate: MessageRow {
                width: messageList.width - messageList.leftMargin - messageList.rightMargin
                theme: chatPane.theme
                msgData: model
                isGroupChat: chatPane.isGroupChat
                onCopyBubbleRequested: function(txt) {
                    bubbleCopyMenu.copyTargetText = txt
                    bubbleCopyMenu.popup()
                }
                onImageClicked: function(u, p, n) { imageViewer.openImage(u, p, n) }
                onImageContextMenuRequested: function(u, p, n) {
                    imageActionMenu.targetUrl = u
                    imageActionMenu.targetPath = p
                    imageActionMenu.targetName = n
                    imageActionMenu.popup()
                }
                onVideoClicked: function(p) { platformHelper.openFile(p, "video") }
                onDownloadFileRequested: function(id) { groupManager.downloadGroupFile(id) }
                onCancelTransferRequested: function(id) { transferManager.cancelTransfer(id) }
                onOpenFileRequested: function(p) { platformHelper.openFile(p, "file") }
                onRevealFileRequested: function(p) { platformHelper.revealInFolder(p) }
                onSaveFileRequested: function(p, n) {
                    var saved = platformHelper.saveToPublicStorage(p, n, "file")
                    chatToast.show(saved.length > 0 ? qsTr("已保存到 Download/Lanora") : qsTr("保存失败"))
                }
            }
        }

        ChatInputBar {
            id: chatInputBar
            Layout.fillWidth: true
            theme: chatPane.theme
            connected: chatPane.isConnected
            onAttachClicked: {
                if (platformHelper.isAndroid) platformHelper.pickFiles()
                else filePicker.open()
            }
            onScreenshotRequested: chatPane.screenshotRequested()
            onRecordScreenRequested: chatPane.recordScreenRequested()
            onPreviewImageRequested: function(u) {
                var str = u.toString()
                var parts = str.split("/")
                var name = parts.length > 0 ? parts[parts.length - 1] : qsTr("待发送图片")
                imageViewer.openImage(str, "", name)
            }
            onSendTextRequested: function(text) {
                if (chatPane.isGroupChat) groupManager.sendText(text)
                else transferManager.sendText(text)
            }
            onSendFilesRequested: function(urls) {
                if (chatPane.isGroupChat) groupManager.sendFiles(urls)
                else transferManager.sendFiles(urls)
            }
            onToastRequested: function(msg) { chatToast.show(msg) }
        }
    }

    Menu {
        id: bubbleCopyMenu
        property string copyTargetText: ""
        padding: 6
        focus: false
        modal: false

        background: Rectangle {
            implicitWidth: 112
            radius: 14
            color: chatPane.theme.surfaceBg
            border.width: 1
            border.color: chatPane.theme.divider
        }

        MenuItem {
            text: qsTr("复制")
            focusPolicy: Qt.NoFocus
            onTriggered: {
                platformHelper.copyToClipboard(bubbleCopyMenu.copyTargetText)
                chatToast.show(qsTr("已复制"))
            }
            contentItem: Text {
                text: parent.text; color: chatPane.theme.textPrimary; font.pixelSize: 14
                verticalAlignment: Text.AlignVCenter; leftPadding: 10
            }
            background: Rectangle { radius: 8; color: parent.highlighted ? chatPane.theme.pageBg : "transparent" }
        }
    }

    Menu {
        id: imageActionMenu
        property string targetUrl: ""
        property string targetPath: ""
        property string targetName: ""
        padding: 6
        focus: false
        modal: false

        background: Rectangle {
            implicitWidth: 132
            radius: 14
            color: chatPane.theme.surfaceBg
            border.width: 1
            border.color: chatPane.theme.divider
        }

        MenuItem {
            text: qsTr("复制图片")
            focusPolicy: Qt.NoFocus
            onTriggered: {
                var src = imageActionMenu.targetPath.length > 0 ? imageActionMenu.targetPath : imageActionMenu.targetUrl
                var ok = platformHelper.copyImageToClipboard(src)
                chatToast.show(ok ? qsTr("已复制图片") : qsTr("复制失败"))
            }
            contentItem: Text {
                text: parent.text; color: chatPane.theme.textPrimary; font.pixelSize: 14
                verticalAlignment: Text.AlignVCenter; leftPadding: 10
            }
            background: Rectangle { radius: 8; color: parent.highlighted ? chatPane.theme.pageBg : "transparent" }
        }

        MenuItem {
            text: qsTr("查看大图")
            focusPolicy: Qt.NoFocus
            onTriggered: imageViewer.openImage(imageActionMenu.targetUrl, imageActionMenu.targetPath, imageActionMenu.targetName)
            contentItem: Text {
                text: parent.text; color: chatPane.theme.textPrimary; font.pixelSize: 14
                verticalAlignment: Text.AlignVCenter; leftPadding: 10
            }
            background: Rectangle { radius: 8; color: parent.highlighted ? chatPane.theme.pageBg : "transparent" }
        }
    }

    DropArea {
        id: fileDropArea
        anchors.fill: parent
        enabled: chatPane.hasActivePeer && chatPane.isConnected
        onDropped: function(drop) {
            if (drop.hasUrls && drop.urls.length > 0) {
                if (chatPane.isGroupChat) groupManager.sendFiles(drop.urls)
                else transferManager.sendFiles(drop.urls)
                drop.acceptProposedAction()
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        anchors.margins: 12
        radius: 16
        color: chatPane.theme.accentSoft
        opacity: fileDropArea.containsDrag ? 0.85 : 0.0
        visible: opacity > 0
        border.width: 1.5
        border.color: chatPane.theme.accent
        Behavior on opacity { NumberAnimation { duration: 120 } }

        Text {
            anchors.centerIn: parent
            text: qsTr("松开以发送文件")
            color: chatPane.theme.accent
            font.pixelSize: 15
            font.weight: Font.Medium
        }
    }

    GroupMembersDialog { id: membersDialog; theme: chatPane.theme }
    ImageLightbox {
        id: imageViewer
        theme: chatPane.theme
        onToastRequested: function(msg) { chatToast.show(msg) }
        onOcrRequested: function(src) { chatPane.ocrRequested(src) }
    }

    Shortcut {
        sequences: [StandardKey.Paste]
        enabled: chatPane.hasActivePeer && chatPane.isConnected && !chatInputBar.inputFocused && !imageViewer.visible
        onActivated: chatInputBar.tryPasteImage()
    }

    Connections {
        target: transferManager
        function onSpeedTestCompleted(peerId, summary) {
            if (peerId === transferManager.activePeerId && summary.length > 0) {
                chatToast.show(summary)
            }
        }
    }

    Rectangle {
        id: chatToast
        parent: Overlay.overlay
        property string message: ""
        function show(msg) { message = msg; chatToastTimer.restart(); opacity = 1 }

        anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined
        anchors.top: parent ? parent.top : undefined
        anchors.topMargin: 72
        height: 34
        width: chatToastText.implicitWidth + 28
        radius: 17
        color: "#DD1E293B"
        opacity: 0
        visible: opacity > 0
        z: 999

        Behavior on opacity { NumberAnimation { duration: 160 } }
        Text { id: chatToastText; anchors.centerIn: parent; text: chatToast.message; color: "#FFFFFF"; font.pixelSize: 13 }
        Timer { id: chatToastTimer; interval: 2200; onTriggered: chatToast.opacity = 0 }
    }
}
