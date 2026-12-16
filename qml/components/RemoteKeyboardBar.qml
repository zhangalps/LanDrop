import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

// Bottom IME text injection bar + quick shortcut keys strip (essential for Android & Chinese input).
Column {
    id: kbBar
    required property QtObject theme
    property bool active: false

    signal closeRequested()
    signal feedbackMessage(string msg)

    function focusInput() { textInputField.forceActiveFocus() }

    visible: active && remoteDesktop.viewing
    anchors.bottom: parent.bottom
    anchors.bottomMargin: platformHelper.isAndroid ? 18 : 14
    anchors.horizontalCenter: parent.horizontalCenter
    width: Math.min(parent.width - 24, 560)
    spacing: 8
    z: 18

    // Horizontal quick keys strip
    Flickable {
        width: parent.width
        height: 30
        contentWidth: quickRow.implicitWidth
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Row {
            id: quickRow
            spacing: 6
            Repeater {
                model: [
                    { label: "Esc",   keys: [Qt.Key_Escape] },
                    { label: "Tab",   keys: [Qt.Key_Tab] },
                    { label: "⌫",     keys: [Qt.Key_Backspace] },
                    { label: "Win",   keys: [Qt.Key_Meta] },
                    { label: "Ctrl+C", keys: [Qt.Key_Control, Qt.Key_C] },
                    { label: "Ctrl+V", keys: [Qt.Key_Control, Qt.Key_V] },
                    { label: "Ctrl+Z", keys: [Qt.Key_Control, Qt.Key_Z] },
                    { label: "Alt+Tab", keys: [Qt.Key_Alt, Qt.Key_Tab] },
                    { label: "←",     keys: [Qt.Key_Left] },
                    { label: "↑",     keys: [Qt.Key_Up] },
                    { label: "↓",     keys: [Qt.Key_Down] },
                    { label: "→",     keys: [Qt.Key_Right] },
                    { label: "Del",   keys: [Qt.Key_Delete] }
                ]
                delegate: Button {
                    focusPolicy: Qt.NoFocus
                    height: 28; leftPadding: 10; rightPadding: 10
                    text: modelData.label
                    onClicked: remoteDesktop.sendKeyCombo(modelData.keys)
                    background: Rectangle {
                        radius: 14
                        color: parent.pressed ? kbBar.theme.accent : "#CC0F172A"
                        border.width: 1; border.color: "#33FFFFFF"
                    }
                    contentItem: Text {
                        text: parent.text; color: "#F1F5F9"; font.pixelSize: 11; font.weight: Font.Medium
                        horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                    }
                }
            }
        }
    }

    // Text Input Capsule
    Rectangle {
        width: parent.width
        height: 46
        radius: 23
        color: "#E60F172A"
        border.width: 1
        border.color: "#33FFFFFF"

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 8
            spacing: 8

            TextField {
                id: textInputField
                Layout.fillWidth: true
                placeholderText: qsTr("先点击远程电脑输入框，再输入文字发送...")
                placeholderTextColor: "#94A3B8"
                color: "#FFFFFF"
                font.pixelSize: 13
                background: null
                onAccepted: sendTextBtn.clicked()
                Keys.onEscapePressed: kbBar.closeRequested()
            }

            Button {
                focusPolicy: Qt.NoFocus
                height: 32; leftPadding: 10; rightPadding: 10
                text: qsTr("回车")
                onClicked: {
                    remoteDesktop.sendKeyCombo([Qt.Key_Return])
                    kbBar.feedbackMessage(qsTr("已发送回车"))
                }
                background: Rectangle { radius: 16; color: "#26FFFFFF" }
                contentItem: Text {
                    text: parent.text; color: "#FFFFFF"; font.pixelSize: 12
                    horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                }
            }

            Button {
                id: sendTextBtn
                focusPolicy: Qt.NoFocus
                height: 32; leftPadding: 12; rightPadding: 12
                text: qsTr("发送")
                onClicked: {
                    Qt.inputMethod.commit()
                    var txt = textInputField.text.length > 0 ? textInputField.text : textInputField.displayText
                    if (txt.length > 0) {
                        remoteDesktop.sendText(txt)
                        textInputField.clear()
                        textInputField.forceActiveFocus()
                        kbBar.feedbackMessage(qsTr("已键入远程焦点处"))
                    }
                }
                background: Rectangle { radius: 16; color: kbBar.theme.accent }
                contentItem: Text {
                    text: parent.text; color: "#FFFFFF"; font.pixelSize: 12
                    horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                }
            }
        }
    }
}
