import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

Rectangle {
    id: inputBar
    required property QtObject theme
    property bool connected: false
    property var pendingImageUrls: []
    readonly property bool inputFocused: inputArea.activeFocus

    signal attachClicked()
    signal screenshotRequested()
    signal recordScreenRequested()
    signal previewImageRequested(url imageUrl)
    signal sendTextRequested(string text)
    signal sendFilesRequested(var urls)
    signal toastRequested(string message)

    function appendPendingImageUrl(url) {
        if (!url || url.toString().length === 0)
            return
        var next = inputBar.pendingImageUrls.slice()
        next.push(url)
        inputBar.pendingImageUrls = next
    }

    function insertInputText(txt) {
        if (!txt || txt.length === 0)
            return
        inputArea.insert(inputArea.cursorPosition, txt)
        inputArea.forceActiveFocus()
    }

    function tryPasteImage() {
        if (!inputBar.connected || !platformHelper.hasClipboardImage())
            return false
        var urls = platformHelper.saveClipboardImagesToTemp()
        if (!urls || urls.length === 0)
            return false
        var next = inputBar.pendingImageUrls.slice()
        for (var i = 0; i < urls.length; ++i)
            next.push(urls[i])
        inputBar.pendingImageUrls = next
        return true
    }

    function submitPending() {
        if (!inputBar.connected)
            return
        if (inputBar.pendingImageUrls.length > 0) {
            inputBar.sendFilesRequested(inputBar.pendingImageUrls)
            inputBar.pendingImageUrls = []
        }
        if (inputArea.text.trim().length > 0) {
            inputBar.sendTextRequested(inputArea.text)
            inputArea.clear()
        }
    }

    implicitHeight: barColumn.implicitHeight + (platformHelper.isAndroid ? 19 : 11)
    Behavior on implicitHeight { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
    color: theme.chatBarBg

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: 1
        color: inputBar.theme.divider
    }

    ColumnLayout {
        id: barColumn
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: 0

        PendingImagePreview {
            Layout.fillWidth: true
            theme: inputBar.theme
            imageUrls: inputBar.pendingImageUrls
            onPreviewRequested: function(u) { inputBar.previewImageRequested(u) }
            onRemoveAtRequested: function(idx) {
                var next = inputBar.pendingImageUrls.slice()
                next.splice(idx, 1)
                inputBar.pendingImageUrls = next
            }
            onClearAllRequested: inputBar.pendingImageUrls = []
        }

        RowLayout {
            id: inputRow
            Layout.fillWidth: true
            Layout.leftMargin: 14
            Layout.rightMargin: 14
            Layout.topMargin: 11
            spacing: 10

        Button {
            enabled: inputBar.connected
            Layout.preferredWidth: 44
            Layout.preferredHeight: 44
            Layout.alignment: Qt.AlignBottom
            onClicked: inputBar.attachClicked()

            background: Rectangle {
                radius: 22
                color: parent.hovered ? inputBar.theme.divider : inputBar.theme.inputBg
            }

            contentItem: Canvas {
                id: plusCanvas
                opacity: inputBar.connected ? 1.0 : 0.4
                onPaint: {
                    var ctx = getContext("2d")
                    ctx.clearRect(0, 0, width, height)
                    ctx.strokeStyle = inputBar.theme.textPrimary
                    ctx.lineWidth = 1.8
                    ctx.lineCap = "round"
                    ctx.beginPath()
                    ctx.moveTo(width * 0.50, height * 0.30)
                    ctx.lineTo(width * 0.50, height * 0.70)
                    ctx.moveTo(width * 0.30, height * 0.50)
                    ctx.lineTo(width * 0.70, height * 0.50)
                    ctx.stroke()
                }
                Connections {
                    target: inputBar.theme
                    function onTextPrimaryChanged() { plusCanvas.requestPaint() }
                }
            }
        }

        Button {
            visible: platformHelper.isWindows
            enabled: inputBar.connected
            Layout.preferredWidth: 44
            Layout.preferredHeight: 44
            Layout.alignment: Qt.AlignBottom
            hoverEnabled: true
            ToolTip.visible: hovered
            ToolTip.text: qsTr("截图 / OCR 识字")
            onClicked: inputBar.screenshotRequested()

            background: Rectangle {
                radius: 22
                color: parent.hovered ? inputBar.theme.divider : inputBar.theme.inputBg
            }

            contentItem: Canvas {
                id: shotCanvas
                opacity: inputBar.connected ? 1.0 : 0.4
                onPaint: {
                    var ctx = getContext("2d")
                    ctx.clearRect(0, 0, width, height)
                    ctx.strokeStyle = inputBar.theme.textPrimary
                    ctx.lineWidth = 1.6
                    ctx.lineCap = "round"
                    ctx.lineJoin = "round"
                    var l = width * 0.28, r = width * 0.72, t = height * 0.28, b = height * 0.72, d = width * 0.12
                    ctx.beginPath()
                    ctx.moveTo(l, t + d); ctx.lineTo(l, t); ctx.lineTo(l + d, t)
                    ctx.moveTo(r - d, t); ctx.lineTo(r, t); ctx.lineTo(r, t + d)
                    ctx.moveTo(l, b - d); ctx.lineTo(l, b); ctx.lineTo(l + d, b)
                    ctx.moveTo(r - d, b); ctx.lineTo(r, b); ctx.lineTo(r, b - d)
                    ctx.stroke()
                }
                Connections {
                    target: inputBar.theme
                    function onTextPrimaryChanged() { shotCanvas.requestPaint() }
                }
            }
        }

        Button {
            visible: screenRecorder.supported
            enabled: inputBar.connected
            Layout.preferredWidth: 44
            Layout.preferredHeight: 44
            Layout.alignment: Qt.AlignBottom
            hoverEnabled: true
            ToolTip.visible: hovered
            ToolTip.text: qsTr("录制屏幕")
            onClicked: inputBar.recordScreenRequested()

            background: Rectangle {
                radius: 22
                color: parent.hovered ? inputBar.theme.divider : inputBar.theme.inputBg
            }

            contentItem: Canvas {
                id: recIconCanvas
                opacity: inputBar.connected ? 1.0 : 0.4
                onPaint: {
                    var ctx = getContext("2d")
                    ctx.clearRect(0, 0, width, height)
                    ctx.strokeStyle = inputBar.theme.textPrimary
                    ctx.lineWidth = 1.6
                    ctx.beginPath()
                    ctx.arc(width * 0.50, height * 0.50, width * 0.22, 0, Math.PI * 2)
                    ctx.stroke()
                    ctx.fillStyle = "#EF4444"
                    ctx.beginPath()
                    ctx.arc(width * 0.50, height * 0.50, width * 0.10, 0, Math.PI * 2)
                    ctx.fill()
                }
                Connections {
                    target: inputBar.theme
                    function onTextPrimaryChanged() { recIconCanvas.requestPaint() }
                }
            }
        }

        // Full-area touch target input capsule
        Rectangle {
            id: inputCapsule
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(116, Math.max(44, inputArea.implicitHeight + 18))
            radius: 22
            color: inputBar.theme.inputBg
            border.width: inputArea.activeFocus ? 1.2 : 1
            border.color: inputArea.activeFocus ? inputBar.theme.accent : inputBar.theme.divider

            MouseArea {
                anchors.fill: parent
                enabled: inputBar.connected
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: Qt.IBeamCursor
                onClicked: function(mouse) {
                    inputArea.forceActiveFocus()
                    if (mouse.button === Qt.RightButton) inputActionBar.open()
                    else if (platformHelper.isAndroid) Qt.inputMethod.show()
                }
                onPressAndHold: {
                    inputArea.forceActiveFocus()
                    inputActionBar.open()
                }
            }

            ChatInputActionMenu {
                id: inputActionBar
                x: Math.max(0, Math.min(inputCapsule.width - width, 8))
                theme: inputBar.theme
                hasText: inputArea.text.length > 0
                onPasteRequested: {
                    if (!inputBar.tryPasteImage()) {
                        var clip = platformHelper.clipboardText()
                        if (clip && clip.length > 0) inputArea.insert(inputArea.cursorPosition, clip)
                    }
                }
                onCopyRequested: {
                    var txt = inputArea.selectedText.length > 0 ? inputArea.selectedText : inputArea.text
                    platformHelper.copyToClipboard(txt)
                    inputBar.toastRequested(qsTr("已复制"))
                }
                onSelectAllRequested: inputArea.selectAll()
                onClearRequested: inputArea.clear()
            }

            Flickable {
                id: inputFlick
                anchors.fill: parent
                anchors.leftMargin: 16; anchors.rightMargin: 16
                anchors.topMargin: 6; anchors.bottomMargin: 6
                contentWidth: width
                contentHeight: Math.max(height, inputArea.implicitHeight)
                clip: true

                TextArea {
                    id: inputArea
                    width: inputFlick.width
                    height: Math.max(inputFlick.height, implicitHeight)
                    enabled: inputBar.connected
                    color: inputBar.theme.textPrimary
                    placeholderText: inputBar.connected ? qsTr("输入消息") : ""
                    placeholderTextColor: inputBar.theme.textMuted
                    font.pixelSize: 14
                    wrapMode: TextArea.Wrap
                    verticalAlignment: TextEdit.AlignVCenter
                    selectByMouse: !platformHelper.isAndroid
                    ContextMenu.menu: null
                    background: null
                    padding: 0

                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.RightButton | (platformHelper.isAndroid ? Qt.LeftButton : Qt.NoButton)
                        propagateComposedEvents: true
                        onClicked: function(mouse) {
                            if (mouse.button === Qt.RightButton) {
                                inputArea.forceActiveFocus()
                                inputActionBar.open()
                            } else {
                                mouse.accepted = false
                            }
                        }
                        onPressAndHold: {
                            inputArea.forceActiveFocus()
                            inputActionBar.open()
                        }
                    }

                    Keys.onPressed: function(event) {
                        if (event.matches(StandardKey.Paste)) {
                            if (inputBar.tryPasteImage()) {
                                event.accepted = true
                            }
                        }
                    }

                    Keys.onReturnPressed: function(event) {
                        if (event.modifiers & Qt.ShiftModifier) {
                            event.accepted = false
                        } else {
                            event.accepted = true
                            inputBar.submitPending()
                        }
                    }
                }
            }
        }

        Button {
            id: sendBtn
            enabled: inputBar.connected && (inputArea.text.trim().length > 0 || inputBar.pendingImageUrls.length > 0)
            Layout.preferredWidth: 68
            Layout.preferredHeight: 44
            Layout.alignment: Qt.AlignBottom
            text: qsTr("发送")
            scale: pressed ? 0.95 : 1.0
            Behavior on scale { NumberAnimation { duration: 100 } }
            onClicked: inputBar.submitPending()

            background: Rectangle {
                radius: 22
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop {
                        position: 0.0
                        color: !sendBtn.enabled
                               ? inputBar.theme.divider
                               : (sendBtn.hovered ? inputBar.theme.accentHover : inputBar.theme.accent)
                    }
                    GradientStop {
                        position: 1.0
                        color: !sendBtn.enabled
                               ? inputBar.theme.divider
                               : (sendBtn.hovered ? inputBar.theme.accent : inputBar.theme.accentMid)
                    }
                }
            }
            contentItem: Text {
                text: sendBtn.text
                color: sendBtn.enabled ? "#FFFFFF" : inputBar.theme.textMuted
                font.pixelSize: 14
                font.weight: Font.Medium
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
        }
        }
    }
}
