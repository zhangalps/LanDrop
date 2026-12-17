import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import "MarkdownRenderer.js" as MdRenderer

// Clean card for OCR Markdown output: segmented Preview/Edit toggle, primary Copy/Translate,
// overflow menu for Save As / Open File, and dedicated bottom status strip (never truncated).
Rectangle {
    id: root
    required property QtObject theme
    property string markdownText: ""
    property string mode: "preview" // "preview" | "edit"
    property string statusText: ""
    property string errorText: ""
    property bool busy: false
    property string savedMdPath: ""

    signal copyRequested(string text)
    signal saveAsRequested(string text)
    signal openFileRequested()
    signal translateRequested(string text)

    function setMarkdown(txt) {
        markdownText = txt
        if (editArea.text !== txt) editArea.text = txt
    }

    function formatForPreview(raw) {
        if (!raw || raw.trim().length === 0) return ""
        return MdRenderer.toRichHtml(
            raw,
            root.theme.textPrimary.toString(),
            root.theme.textMuted.toString(),
            root.theme.inputBg.toString(),
            root.theme.divider.toString(),
            root.theme.accent.toString()
        )
    }

    radius: 16
    color: root.theme.surfaceBg
    border.width: 1
    border.color: root.theme.bubbleBorder

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // Card Sub-header: concise title + Preview/Edit + Copy + Translate + More
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 48

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 12
                spacing: 8

                Text {
                    text: qsTr("识别结果")
                    color: root.theme.textPrimary
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    Layout.fillWidth: true
                }

                // Preview / Edit Segmented Switch
                Rectangle {
                    Layout.preferredHeight: 28
                    Layout.preferredWidth: modeSwitchRow.implicitWidth + 4
                    radius: 8
                    color: root.theme.inputBg
                    border.width: 1
                    border.color: root.theme.divider

                    Row {
                        id: modeSwitchRow
                        anchors.centerIn: parent
                        spacing: 2
                        Repeater {
                            model: [
                                { key: "preview", label: qsTr("预览") },
                                { key: "edit",    label: qsTr("编辑") }
                            ]
                            delegate: Rectangle {
                                readonly property bool sel: root.mode === modelData.key
                                width: modeLbl.implicitWidth + 16
                                height: 22
                                radius: 6
                                color: sel ? root.theme.surfaceBg : (modeMa.containsMouse ? root.theme.accentSoft : "transparent")
                                border.width: sel ? 1 : 0
                                border.color: root.theme.divider

                                Text {
                                    id: modeLbl
                                    anchors.centerIn: parent
                                    text: modelData.label
                                    color: sel ? root.theme.accent : root.theme.textMuted
                                    font.pixelSize: 11
                                    font.weight: sel ? Font.Medium : Font.Normal
                                }
                                MouseArea {
                                    id: modeMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    onClicked: root.mode = modelData.key
                                }
                            }
                        }
                    }
                }

                Button {
                    enabled: root.markdownText.trim().length > 0
                    text: qsTr("复制")
                    Layout.preferredHeight: 28
                    leftPadding: 10; rightPadding: 10
                    onClicked: root.copyRequested(root.markdownText)
                    background: Rectangle { radius: 8; color: parent.hovered ? root.theme.accentSoft : root.theme.inputBg }
                    contentItem: Text {
                        text: parent.text
                        color: parent.enabled ? root.theme.accent : root.theme.textMuted
                        font.pixelSize: 12
                        horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                    }
                }

                Button {
                    id: translateMdBtn
                    enabled: root.markdownText.trim().length > 0
                    text: qsTr("翻译")
                    Layout.preferredHeight: 28
                    leftPadding: 12; rightPadding: 12
                    onClicked: root.translateRequested(root.markdownText)
                    background: Rectangle {
                        radius: 8
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: translateMdBtn.enabled ? root.theme.accent : root.theme.divider }
                            GradientStop { position: 1.0; color: translateMdBtn.enabled ? root.theme.accentMid : root.theme.divider }
                        }
                    }
                    contentItem: Text {
                        text: translateMdBtn.text
                        color: translateMdBtn.enabled ? "#FFFFFF" : root.theme.textMuted
                        font.pixelSize: 12; font.weight: Font.Medium
                        horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                    }
                }

                // Overflow menu button for secondary actions (Save As / Open File)
                Button {
                    id: moreBtn
                    enabled: root.markdownText.trim().length > 0 || root.savedMdPath.length > 0
                    text: "⋯"
                    Layout.preferredHeight: 28
                    Layout.preferredWidth: 28
                    onClicked: moreMenu.open()
                    background: Rectangle { radius: 8; color: parent.hovered ? root.theme.accentSoft : root.theme.inputBg }
                    contentItem: Text {
                        text: parent.text
                        color: parent.enabled ? root.theme.textBody : root.theme.textMuted
                        font.pixelSize: 14; font.weight: Font.Bold
                        horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                    }

                    Menu {
                        id: moreMenu
                        y: moreBtn.height + 4
                        MenuItem {
                            enabled: root.markdownText.trim().length > 0
                            text: qsTr("另存为 Markdown...")
                            onTriggered: root.saveAsRequested(root.markdownText)
                        }
                        MenuItem {
                            enabled: root.savedMdPath.length > 0
                            text: qsTr("打开自动保存文件")
                            onTriggered: root.openFileRequested()
                        }
                    }
                }
            }

            Rectangle {
                anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                height: 1; color: root.theme.divider
            }
        }

        // Content Area: Preview (Rendered Markdown + Math) or Edit (Raw Markdown)
        Flickable {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.margins: 14
            clip: true
            contentWidth: width
            contentHeight: root.mode === "preview" ? previewArea.implicitHeight : editArea.implicitHeight

            TextArea {
                id: previewArea
                visible: root.mode === "preview"
                width: parent.width
                readOnly: true
                selectByMouse: true
                textFormat: TextEdit.RichText
                text: root.markdownText.trim().length > 0 ? root.formatForPreview(root.markdownText) : ""
                placeholderText: qsTr("识别后的 Markdown 与公式渲染效果将显示在这里，点击右上角「编辑」可修改源码...")
                placeholderTextColor: root.theme.textMuted
                color: root.theme.textPrimary
                font.pixelSize: 14
                wrapMode: TextArea.Wrap
                background: null
                padding: 4
            }

            TextArea {
                id: editArea
                visible: root.mode === "edit"
                width: parent.width
                placeholderText: qsTr("在此编辑 Markdown 源码...")
                placeholderTextColor: root.theme.textMuted
                color: root.theme.textPrimary
                font.pixelSize: 13
                font.family: "Consolas"
                wrapMode: TextArea.Wrap
                selectByMouse: true
                background: null
                padding: 4
                onTextChanged: {
                    if (root.markdownText !== text) {
                        root.markdownText = text
                    }
                }
            }
        }

        // Bottom Status Strip (full width of card, readable path/status without crowding buttons)
        Rectangle {
            visible: root.errorText.length > 0 || root.statusText.length > 0
            Layout.fillWidth: true
            Layout.preferredHeight: 32
            color: root.theme.pageBg
            radius: 0

            Rectangle {
                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                height: 1; color: root.theme.divider
            }

            Text {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                verticalAlignment: Text.AlignVCenter
                text: root.errorText.length > 0 ? root.errorText : root.statusText
                color: root.errorText.length > 0
                       ? root.theme.dangerText
                       : (root.busy ? root.theme.accent : root.theme.textMuted)
                font.pixelSize: 11
                elide: Text.ElideMiddle
            }
        }
    }
}
