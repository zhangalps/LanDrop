import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Dialogs
import QtQuick.Layouts

Rectangle {
    id: ocrPane
    required property QtObject theme
    property string currentFileName: ""
    property string savedMdPath: ""
    property string statusText: qsTr("拖入或选择图片 / PDF，左侧预览原件，右侧对照识别后的 Markdown")
    property string errorText: ""
    property int currentPageIndex: 0

    signal translateTextRequested(string text)
    signal toastRequested(string message)

    color: ocrPane.theme.pageBg

    FileDialog {
        id: filePicker
        title: qsTr("选择图片或 PDF 文件")
        nameFilters: [qsTr("图片与 PDF (*.png *.jpg *.jpeg *.bmp *.webp *.pdf)"), qsTr("所有文件 (*)")]
        onAccepted: {
            var chosen = selectedFile
            if (chosen && chosen.toString().length > 0) {
                Qt.callLater(function() { ocrPane.startFileOcr(chosen) })
            }
        }
    }

    FileDialog {
        id: saveAsPicker
        title: qsTr("另存为 Markdown")
        fileMode: FileDialog.SaveFile
        nameFilters: [qsTr("Markdown 文件 (*.md)")]
        onAccepted: {
            if (aiAssistant.saveMarkdownFile(mdArea.text, selectedFile)) {
                ocrPane.savedMdPath = aiAssistant.localPathFromUrl(selectedFile)
                ocrPane.toastRequested(qsTr("已保存 Markdown 文件"))
            } else {
                ocrPane.toastRequested(qsTr("保存失败"))
            }
        }
    }

    function startFileOcr(fileUrl) {
        var local = aiAssistant.localPathFromUrl(fileUrl)
        var parts = local.replace(/\\/g, "/").split("/")
        currentFileName = parts.length > 0 ? parts[parts.length - 1] : local
        currentPageIndex = 0
        errorText = ""
        savedMdPath = ""
        mdArea.text = ""
        statusText = qsTr("准备识别...")
        aiAssistant.processDocumentOcr(fileUrl)
    }

    Connections {
        target: aiAssistant
        function onPreviewPageUrlsChanged() { ocrPane.currentPageIndex = 0 }
        function onDocumentOcrProgress(text) { ocrPane.statusText = text }
        function onDocumentOcrFinished(ok, mdPath, markdownText, err) {
            if (ok) {
                ocrPane.savedMdPath = mdPath
                ocrPane.statusText = qsTr("已自动保存至: ") + mdPath
                mdArea.text = markdownText
            } else {
                ocrPane.errorText = err
                ocrPane.statusText = qsTr("识别失败")
                if (markdownText.length > 0) mdArea.text = markdownText
            }
        }
        function onModelTestFinished(role, modelName, ok, message) {
            if (role === "ocr") ocrPane.toastRequested(message)
        }
    }

    RowLayout {
        anchors.fill: parent
        spacing: 0

        // Left Column: Original Image / PDF Preview & Drop Zone
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: 1
            spacing: 0

            Rectangle {
                Layout.fillWidth: true; Layout.preferredHeight: 58
                color: ocrPane.theme.surfaceBg
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 18; anchors.rightMargin: 14; spacing: 8
                    Text {
                        text: ocrPane.currentFileName.length > 0 ? ocrPane.currentFileName : qsTr("原图 / 原文件")
                        color: ocrPane.theme.textPrimary; font.pixelSize: 14; font.weight: Font.DemiBold
                        elide: Text.ElideMiddle; Layout.maximumWidth: 140
                    }
                    ModelSelectCombo {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 120
                        theme: ocrPane.theme
                        selectedModel: aiAssistant.ocrModel
                        availableModels: aiAssistant.availableModels
                        onModelChosen: function(m) { aiAssistant.setOcrModel(m) }
                    }
                    Button {
                        text: aiAssistant.testingOcrModel ? qsTr("测试中...") : qsTr("测试")
                        enabled: !aiAssistant.testingOcrModel
                        Layout.preferredHeight: 32; leftPadding: 10; rightPadding: 10
                        onClicked: aiAssistant.testOcrModel()
                        background: Rectangle { radius: 8; color: parent.hovered ? ocrPane.theme.accentSoft : ocrPane.theme.inputBg }
                        contentItem: Text { text: parent.text; color: ocrPane.theme.accent; font.pixelSize: 12; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                    }
                    Row {
                        visible: aiAssistant.previewPageUrls.length > 1
                        spacing: 4
                        Button {
                            enabled: ocrPane.currentPageIndex > 0
                            text: "<"; height: 30; width: 28
                            onClicked: ocrPane.currentPageIndex--
                            background: Rectangle { radius: 8; color: parent.hovered ? ocrPane.theme.accentSoft : ocrPane.theme.inputBg }
                            contentItem: Text { text: parent.text; color: parent.enabled ? ocrPane.theme.textPrimary : ocrPane.theme.textMuted; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                        }
                        Text {
                            height: 30; verticalAlignment: Text.AlignVCenter
                            text: (ocrPane.currentPageIndex + 1) + " / " + aiAssistant.previewPageUrls.length
                            color: ocrPane.theme.textBody; font.pixelSize: 12
                        }
                        Button {
                            enabled: ocrPane.currentPageIndex + 1 < aiAssistant.previewPageUrls.length
                            text: ">"; height: 30; width: 28
                            onClicked: ocrPane.currentPageIndex++
                            background: Rectangle { radius: 8; color: parent.hovered ? ocrPane.theme.accentSoft : ocrPane.theme.inputBg }
                            contentItem: Text { text: parent.text; color: parent.enabled ? ocrPane.theme.textPrimary : ocrPane.theme.textMuted; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                        }
                    }
                    Button {
                        id: pickFileBtn
                        enabled: !aiAssistant.busyOcr
                        text: qsTr("选择图片 / PDF")
                        Layout.preferredHeight: 34; leftPadding: 14; rightPadding: 14
                        onClicked: filePicker.open()
                        background: Rectangle {
                            radius: 10
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0.0; color: pickFileBtn.enabled ? ocrPane.theme.accent : ocrPane.theme.divider }
                                GradientStop { position: 1.0; color: pickFileBtn.enabled ? ocrPane.theme.accentMid : ocrPane.theme.divider }
                            }
                        }
                        contentItem: Text { text: pickFileBtn.text; color: "#FFFFFF"; font.pixelSize: 12; font.weight: Font.Medium; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                    }
                }
                Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; height: 1; color: ocrPane.theme.divider }
            }

            Rectangle {
                Layout.fillWidth: true; Layout.fillHeight: true
                Layout.margins: 14; radius: 16
                color: dropArea.containsDrag ? ocrPane.theme.accentSoft : ocrPane.theme.surfaceBg
                border.width: dropArea.containsDrag ? 1.5 : 1
                border.color: dropArea.containsDrag ? ocrPane.theme.accent : ocrPane.theme.bubbleBorder

                DropArea {
                    id: dropArea
                    anchors.fill: parent
                    enabled: !aiAssistant.busyOcr
                    onDropped: function(drop) {
                        if (drop.hasUrls && drop.urls.length > 0) ocrPane.startFileOcr(drop.urls[0])
                    }
                }

                ColumnLayout {
                    anchors.centerIn: parent
                    visible: aiAssistant.previewPageUrls.length === 0
                    spacing: 10
                    width: parent.width - 48
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: qsTr("拖入图片或 PDF 文件到此处")
                        color: ocrPane.theme.textPrimary; font.pixelSize: 15; font.weight: Font.Medium
                    }
                    Text {
                        Layout.alignment: Qt.AlignHCenter; Layout.fillWidth: true
                        wrapMode: Text.Wrap; horizontalAlignment: Text.AlignHCenter
                        text: qsTr("支持 PNG / JPG / WebP / PDF，左侧展示原件，右侧实时对比 Markdown 识别结果")
                        color: ocrPane.theme.textMuted; font.pixelSize: 12
                    }
                }

                Image {
                    anchors.fill: parent; anchors.margins: 12
                    visible: aiAssistant.previewPageUrls.length > 0
                    source: (aiAssistant.previewPageUrls.length > ocrPane.currentPageIndex)
                            ? aiAssistant.previewPageUrls[ocrPane.currentPageIndex] : ""
                    sourceSize.width: 1920
                    sourceSize.height: 1920
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    smooth: true
                }
            }
        }

        Rectangle { Layout.preferredWidth: 1; Layout.fillHeight: true; color: ocrPane.theme.divider }

        // Right Column: Recognized Markdown Result
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: 1
            spacing: 0

            Rectangle {
                Layout.fillWidth: true; Layout.preferredHeight: 58
                color: ocrPane.theme.surfaceBg
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 18; anchors.rightMargin: 14; spacing: 8
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 2
                        Text { text: qsTr("识别结果 (Markdown)"); color: ocrPane.theme.textPrimary; font.pixelSize: 15; font.weight: Font.DemiBold }
                        Text {
                            text: ocrPane.errorText.length > 0 ? ocrPane.errorText : ocrPane.statusText
                            color: ocrPane.errorText.length > 0 ? ocrPane.theme.dangerText : (aiAssistant.busyOcr ? ocrPane.theme.accent : ocrPane.theme.textMuted)
                            font.pixelSize: 11; elide: Text.ElideMiddle; Layout.fillWidth: true
                        }
                    }
                    Button {
                        enabled: mdArea.text.trim().length > 0
                        text: qsTr("复制"); Layout.preferredHeight: 32; leftPadding: 10; rightPadding: 10
                        onClicked: { platformHelper.copyToClipboard(mdArea.text); ocrPane.toastRequested(qsTr("已复制 Markdown")) }
                        background: Rectangle { radius: 8; color: parent.hovered ? ocrPane.theme.accentSoft : ocrPane.theme.inputBg }
                        contentItem: Text { text: parent.text; color: parent.enabled ? ocrPane.theme.accent : ocrPane.theme.textMuted; font.pixelSize: 12; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                    }
                    Button {
                        enabled: mdArea.text.trim().length > 0
                        text: qsTr("另存为"); Layout.preferredHeight: 32; leftPadding: 10; rightPadding: 10
                        onClicked: saveAsPicker.open()
                        background: Rectangle { radius: 8; color: parent.hovered ? ocrPane.theme.accentSoft : ocrPane.theme.inputBg }
                        contentItem: Text { text: parent.text; color: parent.enabled ? ocrPane.theme.textPrimary : ocrPane.theme.textMuted; font.pixelSize: 12; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                    }
                    Button {
                        enabled: ocrPane.savedMdPath.length > 0
                        text: qsTr("打开文件"); Layout.preferredHeight: 32; leftPadding: 10; rightPadding: 10
                        onClicked: aiAssistant.openLocalPath(ocrPane.savedMdPath)
                        background: Rectangle { radius: 8; color: parent.hovered ? ocrPane.theme.accentSoft : ocrPane.theme.inputBg }
                        contentItem: Text { text: parent.text; color: parent.enabled ? ocrPane.theme.textPrimary : ocrPane.theme.textMuted; font.pixelSize: 12; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                    }
                    Button {
                        id: translateMdBtn
                        enabled: mdArea.text.trim().length > 0
                        text: qsTr("翻译"); Layout.preferredHeight: 32; leftPadding: 12; rightPadding: 12
                        onClicked: ocrPane.translateTextRequested(mdArea.text)
                        background: Rectangle {
                            radius: 8
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0.0; color: translateMdBtn.enabled ? ocrPane.theme.accent : ocrPane.theme.divider }
                                GradientStop { position: 1.0; color: translateMdBtn.enabled ? ocrPane.theme.accentMid : ocrPane.theme.divider }
                            }
                        }
                        contentItem: Text { text: translateMdBtn.text; color: translateMdBtn.enabled ? "#FFFFFF" : ocrPane.theme.textMuted; font.pixelSize: 12; font.weight: Font.Medium; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                    }
                }
                Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; height: 1; color: ocrPane.theme.divider }
            }

            Rectangle {
                Layout.fillWidth: true; Layout.fillHeight: true
                Layout.margins: 14; radius: 16
                color: ocrPane.theme.surfaceBg; border.width: 1; border.color: ocrPane.theme.bubbleBorder
                Flickable {
                    anchors.fill: parent; anchors.margins: 12; clip: true
                    contentWidth: width; contentHeight: mdArea.implicitHeight
                    TextArea {
                        id: mdArea
                        width: parent.width
                        placeholderText: qsTr("识别后的 Markdown 文本将显示在这里，方便与左侧原图逐行对比...")
                        placeholderTextColor: ocrPane.theme.textMuted
                        color: ocrPane.theme.textPrimary; font.pixelSize: 13
                        wrapMode: TextArea.Wrap; selectByMouse: true; background: null; padding: 4
                    }
                }
            }
        }
    }
}
