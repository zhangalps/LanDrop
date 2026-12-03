import QtQuick

Item {
    id: coord
    required property QtObject theme
    property bool canSendToChat: false
    property bool launchedFromChat: false

    signal hideMainWindowRequested()
    signal restoreMainWindowRequested()
    signal sendRecordedFileRequested(url fileUrl)
    signal toastRequested(string message)

    property bool _completedFlag: false

    function start(fromChat) {
        console.log("[ScreenRecord] Coordinator.start() supported=" + screenRecorder.supported + " recording=" + screenRecorder.recording + " fromChat=" + (fromChat === true))
        if (!screenRecorder.supported || screenRecorder.recording)
            return
        launchedFromChat = (fromChat === true)
        _completedFlag = false
        coord.hideMainWindowRequested()
        delayTimer.restart()
    }

    Timer {
        id: delayTimer
        interval: 55
        repeat: false
        onTriggered: {
            console.log("[ScreenRecord] delayTimer triggered -> captureScreenSnapshot")
            var snap = platformHelper.captureScreenSnapshot()
            selector.beginSelect(snap)
        }
    }

    ScreenRecordSelector {
        id: selector
        theme: coord.theme
        onStartRequested: function(sx, sy, rx, ry, rw, rh, dpr, isFull) {
            console.log("[ScreenRecord] onStartRequested rect=" + rx + "," + ry + " " + rw + "x" + rh + " dpr=" + dpr + " isFull=" + isFull)
            var ok = screenRecorder.startRegionRecording(sx, sy, rx, ry, rw, rh, dpr)
            console.log("[ScreenRecord] startRegionRecording returned=" + ok)
            if (!ok) {
                coord.restoreMainWindowRequested()
                return
            }
            if (!isFull) {
                borderWin.paused = false
                borderWin.showAround(sx, sy, rx, ry, rw, rh)
            }
            console.log("[ScreenRecord] showing controlBar...")
            controlBar.showNearRegion(sx, sy, selector.width, rx, ry, rw, rh)
            console.log("[ScreenRecord] controlBar.visible=" + controlBar.visible)
        }
        onCancelled: coord.restoreMainWindowRequested()
    }

    RecordingBorderWindow {
        id: borderWin
        paused: screenRecorder.paused
    }

    RecordingControlBar {
        id: controlBar
    }

    RecordingSaveDialog {
        id: saveDialog
        theme: coord.theme
        canSendToChat: coord.canSendToChat && coord.launchedFromChat
        onSavedAndSendRequested: function(savedPath) {
            var normalized = savedPath.replace(/\\/g, "/")
            var urlStr = normalized.startsWith("/") ? ("file://" + normalized) : ("file:///" + normalized)
            coord.sendRecordedFileRequested(urlStr)
            coord.toastRequested(qsTr("录屏已保存并开始发送"))
        }
        onToastRequested: function(msg) { coord.toastRequested(msg) }
    }

    Connections {
        target: screenRecorder
        function onStateChanged() {
            if (!screenRecorder.recording) {
                borderWin.visible = false
                controlBar.visible = false
                if (!coord._completedFlag) {
                    coord.restoreMainWindowRequested()
                }
            }
        }
        function onRecordingCompleted(tmpPath, suggested, saveDir, durText, sizeText, pw, ph) {
            coord._completedFlag = true
            borderWin.visible = false
            controlBar.visible = false
            coord.restoreMainWindowRequested()
            saveDialog.openForRecording(tmpPath, suggested, saveDir, durText, sizeText, pw, ph)
        }
        function onRecordingError(msg) {
            coord._completedFlag = true
            borderWin.visible = false
            controlBar.visible = false
            coord.restoreMainWindowRequested()
            coord.toastRequested(msg)
        }
    }
}
