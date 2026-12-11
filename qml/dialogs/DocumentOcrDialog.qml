import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Dialogs
import QtQuick.Layouts

Dialog {
    id: dlg
    required property QtObject theme
    property string savedMdPath: ""
    property string statusText: qsTr("拖入图片或 PDF 文件，自动调用 Ollama OCR 并保存为 Markdown")
    property string errorText: ""

    signal translateTextRequested(string text)
    signal toastRequested(string message)

    parent: Overlay.overlay
    anchors.centerIn: parent
    width: Math.min((parent ? parent.width : 640) - 48, 560)
    modal: true
    focus: true
    padding: 22

    enter: Transition {
        NumberAnimation { property: "opacity"; from: 0.0; to: 1.0; duration: 160; easing.type: Easing.OutCubic }
    }
    exit: Transition {
        NumberAnimation { property: "opacity"; from: 1.0; to: 0.0; duration: 110; easing.type: Easing.InCubic }
    }

    FileDialog {
        id: filePicker
        title: qsTr("选择图片或 PDF 文件")
        nameFilters: [qsTr("图片与 PDF (*.png *.jpg *.jpeg *.bmp *.webp *.pdf)"), qsTr("所有文件 (*)")]
        onAccepted: if (selectedFile.toString().length > 0) dlg.startFileOcr(selectedFile)
    }

    FileDialog {
        id: saveAsPicker
        title: qsTr("另存为 Markdown")
        fileMode: FileDialog.SaveFile
        nameFilters: [qsTr("Markdown 文件 (*.md)")]
        onAccepted: {
            if (aiAssistant.saveMarkdownFile(mdArea.text, selectedFile)) {
                dlg.savedMdPath = aiAssistant.localPathFromUrl(selectedFile)
                dlg.toastRequested(qsTr("已保存 Markdown 文件"))
            } else {
                dlg.toastRequested(qsTr("保存失败"))
            }
        }
    }

    function startFileOcr(fileUrl) {
        errorText = ""
        savedMdPath = ""
        mdArea.text = ""
        statusText = qsTr("准备识别...")
        aiAssistant.processDocumentOcr(fileUrl)
    }

    Connections {
        target: aiAssistant
        function onDocumentOcrProgress(text) { dlg.statusText = text }
        function onDocumentOcrFinished(ok, mdPath, markdownText, err) {
            if (ok) {
                dlg.savedMdPath = mdPath
                dlg.statusText = qsTr("已自动保存至: ") + mdPath
                mdArea.text = markdownText
            } else {
                dlg.errorText = err
                dlg.statusText = qsTr("识别失败")
                if (markdownText.length > 0) mdArea.text = markdownText
            }
        }
    }

    background: Rectangle {
        radius: 20; color: dlg.theme.surfaceBg; border.width: 1; border.color: dlg.theme.divider
    }
    Overlay.modal: Rectangle { color: "#440F172A" }

    contentItem: ColumnLayout {
        spacing: 12

        RowLayout {
            Layout.fillWidth: true
            ColumnLayout {
                Layout.fillWidth: true; spacing: 2
                Text { text: qsTr("文档与图片 OCR (Markdown)"); color: dlg.theme.textPrimary; font.pixelSize: 16; font.weight: Font.DemiBold }
                Text { text: qsTr("当前模型: ") + aiAssistant.ocrModel; color: dlg.theme.textMuted; font.pixelSize: 12 }
            }
            Button {
                text: qsTr("关闭"); Layout.preferredHeight: 32; leftPadding: 12; rightPadding: 12
                onClicked: dlg.close()
                background: Rectangle { radius: 10; color: parent.hovered ? dlg.theme.divider : dlg.theme.pageBg }
                contentItem: Text { text: parent.text; color: dlg.theme.textBody; font.pixelSize: 12; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
            }
        }

        Rectangle {
            Layout.fillWidth: true; Layout.preferredHeight: 82; radius: 14
            color: dropArea.containsDrag ? dlg.theme.accentSoft : dlg.theme.inputBg
            border.width: dropArea.containsDrag ? 1.5 : 1
            border.color: dropArea.containsDrag ? dlg.theme.accent : dlg.theme.divider

            DropArea {
                id: dropArea
                anchors.fill: parent
                enabled: !aiAssistant.busyOcr
                onDropped: function(drop) {
                    if (drop.hasUrls && drop.urls.length > 0) dlg.startFileOcr(drop.urls[0])
                }
            }

            RowLayout {
                anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 16; spacing: 12
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 3
                    Text {
                        text: aiAssistant.busyOcr ? dlg.statusText : qsTr("拖拽图片或 PDF 到此处")
                        color: aiAssistant.busyOcr ? dlg.theme.accent : dlg.theme.textPrimary
                        font.pixelSize: 13; font.weight: Font.Medium; elide: Text.ElideRight; Layout.fillWidth: true
                    }
                    Text {
                        text: dlg.errorText.length > 0 ? dlg.errorText : (dlg.savedMdPath.length > 0 ? dlg.statusText : qsTr("支持 PNG / JPG / WebP / PDF，结果自动写入 .md 文件"))
                        color: dlg.errorText.length > 0 ? dlg.theme.dangerText : dlg.theme.textMuted
                        font.pixelSize: 11; elide: Text.ElideMiddle; Layout.fillWidth: true
                    }
                }
                Button {
                    enabled: !aiAssistant.busyOcr
                    text: qsTr("选择文件")
                    Layout.preferredHeight: 34; leftPadding: 14; rightPadding: 14
                    onClicked: filePicker.open()
                    background: Rectangle {
                        radius: 10
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: parent.enabled ? dlg.theme.accent : dlg.theme.divider }
                            GradientStop { position: 1.0; color: parent.enabled ? dlg.theme.accentMid : dlg.theme.divider }
                        }
                    }
                    contentItem: Text { text: parent.text; color: "#FFFFFF"; font.pixelSize: 12; font.weight: Font.Medium; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true; Layout.preferredHeight: 220; radius: 14
            color: dlg.theme.inputBg; border.width: 1; border.color: dlg.theme.divider
            Flickable {
                anchors.fill: parent; anchors.margins: 10; clip: true
                contentWidth: width; contentHeight: mdArea.implicitHeight
                TextArea {
                    id: mdArea
                    width: parent.width
                    placeholderText: qsTr("识别后的 Markdown 内容将显示在这里...")
                    placeholderTextColor: dlg.theme.textMuted
                    color: dlg.theme.textPrimary; font.pixelSize: 13
                    wrapMode: TextArea.Wrap; selectByMouse: true; background: null; padding: 4
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true; spacing: 8
            Button {
                Layout.fillWidth: true; Layout.preferredHeight: 36
                enabled: mdArea.text.trim().length > 0
                text: qsTr("复制 Markdown")
                onClicked: { platformHelper.copyToClipboard(mdArea.text); dlg.toastRequested(qsTr("已复制 Markdown 内容")) }
                background: Rectangle { radius: 10; color: !parent.enabled ? dlg.theme.divider : (parent.hovered ? dlg.theme.accentSoft : dlg.theme.inputBg) }
                contentItem: Text { text: parent.text; color: parent.enabled ? dlg.theme.accent : dlg.theme.textMuted; font.pixelSize: 12; font.weight: Font.Medium; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
            }
            Button {
                Layout.fillWidth: true; Layout.preferredHeight: 36
                enabled: mdArea.text.trim().length > 0
                text: qsTr("另存为...")
                onClicked: saveAsPicker.open()
                background: Rectangle { radius: 10; color: !parent.enabled ? dlg.theme.divider : (parent.hovered ? dlg.theme.accentSoft : dlg.theme.inputBg) }
                contentItem: Text { text: parent.text; color: parent.enabled ? dlg.theme.textPrimary : dlg.theme.textMuted; font.pixelSize: 12; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
            }
            Button {
                Layout.fillWidth: true; Layout.preferredHeight: 36
                enabled: dlg.savedMdPath.length > 0
                text: qsTr("打开文件")
                onClicked: aiAssistant.openLocalPath(dlg.savedMdPath)
                background: Rectangle { radius: 10; color: !parent.enabled ? dlg.theme.divider : (parent.hovered ? dlg.theme.accentSoft : dlg.theme.inputBg) }
                contentItem: Text { text: parent.text; color: parent.enabled ? dlg.theme.textPrimary : dlg.theme.textMuted; font.pixelSize: 12; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
            }
            Button {
                Layout.fillWidth: true; Layout.preferredHeight: 36
                enabled: mdArea.text.trim().length > 0
                text: qsTr("翻译全文")
                onClicked: { dlg.close(); dlg.translateTextRequested(mdArea.text) }
                background: Rectangle {
                    radius: 10
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: parent.enabled ? dlg.theme.accent : dlg.theme.divider }
                        GradientStop { position: 1.0; color: parent.enabled ? dlg.theme.accentMid : dlg.theme.divider }
                    }
                }
                contentItem: Text { text: parent.text; color: parent.enabled ? "#FFFFFF" : dlg.theme.textMuted; font.pixelSize: 12; font.weight: Font.Medium; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
            }
        }
    }
}
