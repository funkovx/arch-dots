import QtQuick
import QtQuick.Window
import QtQuick.Effects

Window {
    id: win
    property var files: []
    property int at: 0
    readonly property var cur: files.length ? files[at] : ({ path: "", name: "", info: [] })
    readonly property bool many: files.length > 1
    readonly property bool anim: /\.gif$/i.test(cur.path)
    readonly property var pic: anim ? gif : still
    property bool panel: true
    property real zoom: 1
    property real panX: 0
    property real panY: 0

    title: "Photo: " + cur.name
    color: "#141414"
    visible: false
    minimumWidth: 420
    minimumHeight: 300

    function url(p) { return p ? "file://" + p.split("/").map(encodeURIComponent).join("/") : "" }
    function go(d) { if (many) at = (at + d + files.length) % files.length }
    function clampPan() {
        const mx = Math.max(0, (holder.width - stage.width) / 2), my = Math.max(0, (holder.height - stage.height) / 2)
        panX = Math.max(-mx, Math.min(mx, panX)); panY = Math.max(-my, Math.min(my, panY))
    }
    function zoomAt(f, x, y) {
        const z = Math.max(1, Math.min(16, zoom * f)), r = z / zoom
        const cx = x - stage.width / 2, cy = y - stage.height / 2
        panX = (panX - cx) * r + cx; panY = (panY - cy) * r + cy
        zoom = z; clampPan()
    }
    function reset() { zoom = 1; panX = 0; panY = 0 }
    onAtChanged: reset()

    // Size the window to the image so there are no empty margins
    function openWindow() {
        if (visible) return
        const maxW = Screen.width * 0.8, maxH = Screen.height * 0.82 - bar.height
        const iw = Math.max(1, pic.implicitWidth), ih = Math.max(1, pic.implicitHeight)
        const k = Math.min(maxW / iw, maxH / ih, 1)
        const w = Math.round(Math.max(520, iw * k)), h = Math.round(Math.max(300, ih * k) + bar.height)
        // Hyprland only obeys hard limits, so set them while the window opens
        width = w; height = h
        minimumWidth = w; maximumWidth = w; minimumHeight = h; maximumHeight = h
        visible = true
        free.start()
    }
    Timer {
        id: free; interval: 400
        onTriggered: { win.maximumWidth = 16777215; win.maximumHeight = 16777215; win.minimumWidth = 420; win.minimumHeight = 300 }
    }

    Component.onCompleted: {
        const a = Qt.application.arguments, x = new XMLHttpRequest()
        x.open("GET", url(a[a.length - 1]), false); x.send()
        const d = JSON.parse(x.responseText)
        files = d.files; at = d.at
        if (!files.length) Qt.quit()
    }

    Item {
        anchors.fill: parent
        focus: true
        Keys.onPressed: e => {
            switch (e.key) {
            case Qt.Key_Right: case Qt.Key_Space: case Qt.Key_Down: win.go(1); break
            case Qt.Key_Left: case Qt.Key_Backspace: case Qt.Key_Up: win.go(-1); break
            case Qt.Key_Home: win.at = 0; break
            case Qt.Key_End: win.at = win.files.length - 1; break
            case Qt.Key_Plus: case Qt.Key_Equal: win.zoomAt(1.25, stage.width / 2, stage.height / 2); break
            case Qt.Key_Minus: win.zoomAt(0.8, stage.width / 2, stage.height / 2); break
            case Qt.Key_0: win.reset(); break
            case Qt.Key_I: win.panel = !win.panel; break
            case Qt.Key_F: case Qt.Key_F11: win.visibility = win.visibility === Window.FullScreen ? Window.Windowed : Window.FullScreen; break
            case Qt.Key_Escape: case Qt.Key_Q: Qt.quit(); break
            default: return
            }
            e.accepted = true
        }

        Item {
            id: stage
            anchors { left: parent.left; right: parent.right; top: parent.top; bottom: bar.top }
            clip: true

            // A blurred copy instead of an empty background
            Image {
                id: back
                anchors.fill: parent
                source: win.url(win.cur.path)
                sourceSize.width: 96
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                visible: false
            }
            MultiEffect {
                anchors.fill: parent
                source: back
                blurEnabled: true; blur: 1; blurMax: 64
                opacity: 0.35
                autoPaddingEnabled: false
            }

            Item {
                id: holder
                readonly property real k: Math.min(stage.width / Math.max(1, win.pic.implicitWidth),
                                                   stage.height / Math.max(1, win.pic.implicitHeight), 1)
                width: win.pic.implicitWidth * k * win.zoom
                height: win.pic.implicitHeight * k * win.zoom
                x: (stage.width - width) / 2 + win.panX
                y: (stage.height - height) / 2 + win.panY

                Image {
                    id: still
                    anchors.fill: parent
                    visible: !win.anim
                    source: win.anim ? "" : win.url(win.cur.path)
                    asynchronous: true; autoTransform: true; mipmap: true; smooth: true; retainWhileLoading: true
                    onStatusChanged: if (!win.anim && (status === Image.Ready || status === Image.Error)) win.openWindow()
                }
                AnimatedImage {
                    id: gif
                    anchors.fill: parent
                    visible: win.anim
                    source: win.anim ? win.url(win.cur.path) : ""
                    onStatusChanged: if (win.anim && (status === Image.Ready || status === Image.Error)) win.openWindow()
                }
            }

            Text {
                anchors.centerIn: parent
                visible: win.pic.status === Image.Error
                text: "This file could not be opened"
                color: "#9a9a9a"; font { family: "Inter"; pixelSize: 15 }
            }

            MouseArea {
                id: mouse
                anchors.fill: parent
                hoverEnabled: true
                property real sx; property real sy; property real px; property real py
                property bool moved: false
                readonly property real edge: Math.max(80, width * 0.2)
                readonly property int side: !win.many || !containsMouse ? 0 : mouseX < edge ? -1 : mouseX > width - edge ? 1 : 0
                cursorShape: side ? Qt.PointingHandCursor : win.zoom > 1 ? (pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor) : Qt.ArrowCursor
                onPressed: e => { sx = e.x; sy = e.y; px = win.panX; py = win.panY; moved = false }
                onPositionChanged: e => {
                    if (!pressed) return
                    if (Math.abs(e.x - sx) + Math.abs(e.y - sy) > 6) moved = true
                    if (win.zoom > 1 && moved) { win.panX = px + e.x - sx; win.panY = py + e.y - sy; win.clampPan() }
                }
                onClicked: if (!moved && side) win.go(side)
                onDoubleClicked: e => { if (side) { win.go(side); return } if (win.zoom > 1) win.reset(); else win.zoomAt(2.5, e.x, e.y) }
                onWheel: w => win.zoomAt(Math.pow(1.0015, w.angleDelta.y), w.x, w.y)
            }
            PinchHandler {
                target: null
                onScaleChanged: d => win.zoomAt(d, centroid.position.x, centroid.position.y)
            }

            Repeater {
                model: [-1, 1]
                Rectangle {
                    required property int modelData
                    width: 44; height: 44; radius: 22
                    color: "#b0141414"; border { width: 1; color: "#26ffffff" }
                    x: modelData < 0 ? 16 : stage.width - width - 16
                    anchors.verticalCenter: parent.verticalCenter
                    opacity: !win.many ? 0 : mouse.side === modelData ? 1 : mouse.containsMouse ? 0.45 : 0
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                    Text {
                        anchors.centerIn: parent; anchors.horizontalCenterOffset: modelData < 0 ? -1 : 1; anchors.verticalCenterOffset: -2
                        text: modelData < 0 ? "‹" : "›"
                        color: "#ffffff"; font { family: "Inter"; pixelSize: 30 }
                    }
                }
            }

            Rectangle {
                visible: win.zoom > 1.01
                anchors { top: parent.top; horizontalCenter: parent.horizontalCenter; topMargin: 12 }
                width: zt.width + 20; height: 26; radius: 13; color: "#b0141414"
                Text { id: zt; anchors.centerIn: parent; text: "×" + win.zoom.toFixed(1); color: "#e2e2e2"; font { family: "Inter"; pixelSize: 12; weight: Font.Medium } }
            }
        }

        Rectangle {
            id: bar
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: !win.panel ? 0 : win.many ? 118 : 58
            visible: win.panel
            color: "#1c1c1c"
            Rectangle { width: parent.width; height: 1; color: "#14ffffff" }

            ListView {
                visible: win.many
                anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 10; leftMargin: 14; rightMargin: 14 }
                height: 48
                orientation: ListView.Horizontal
                spacing: 6; clip: true
                model: win.files.length
                currentIndex: win.at
                highlightMoveDuration: 160; highlightRangeMode: ListView.ApplyRange
                preferredHighlightBegin: width / 2 - 24; preferredHighlightEnd: width / 2 + 24
                delegate: Rectangle {
                    required property int index
                    readonly property bool on: index === win.at
                    width: 48; height: 48; radius: 7; color: "#2b2b2b"
                    Image {
                        id: th
                        anchors.fill: parent; visible: false
                        source: win.url(win.files[index].path)
                        sourceSize { width: 96; height: 96 }
                        fillMode: Image.PreserveAspectCrop; asynchronous: true; autoTransform: true
                    }
                    Rectangle { id: mask; anchors.fill: parent; radius: 7; visible: false; layer.enabled: true }
                    MultiEffect {
                        anchors.fill: parent; source: th; maskEnabled: true; maskSource: mask
                        opacity: parent.on ? 1 : ta.containsMouse ? 0.85 : 0.5
                        Behavior on opacity { NumberAnimation { duration: 120 } }
                    }
                    Rectangle { anchors.fill: parent; radius: 7; color: "transparent"; border { width: parent.on ? 2 : 0; color: "#ff4d4d" } }
                    MouseArea { id: ta; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.at = index }
                }
            }

            Item {
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 16; rightMargin: 16 }
                height: 58
                Column {
                    anchors { left: parent.left; right: count.left; rightMargin: 16; verticalCenter: parent.verticalCenter }
                    spacing: 4
                    Text {
                        width: parent.width; elide: Text.ElideMiddle
                        text: win.cur.name; color: "#ffffff"; font { family: "Inter"; pixelSize: 14; weight: Font.DemiBold }
                    }
                    Text {
                        width: parent.width; elide: Text.ElideRight
                        readonly property int iw: win.pic.status === Image.Ready ? win.pic.implicitWidth : 0
                        readonly property int ih: win.pic.status === Image.Ready ? win.pic.implicitHeight : 0
                        readonly property int mp: Math.round(iw * ih / 1e6)
                        text: (iw ? [iw + " × " + ih + (mp >= 1 ? " (" + mp + " MP)" : "")] : []).concat(win.cur.info).join("   ·   ")
                        color: "#9a9a9a"; font { family: "Inter"; pixelSize: 12 }
                    }
                }
                Text {
                    id: count
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    text: win.many ? (win.at + 1) + " of " + win.files.length : ""
                    color: "#7a7a7a"; font { family: "Inter"; pixelSize: 12 }
                }
            }
        }
    }
}
