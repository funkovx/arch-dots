import QtQuick
import QtQuick.Window
import QtQuick.Controls.Basic
import QtQuick.Pdf

ApplicationWindow {
    id: win
    readonly property string path: { const a = Qt.application.arguments; return a[a.length - 1] }
    property bool rail: true          // narrow strip of page thumbnails
    property string fit: "width"      // width, page, or "" for a manual zoom
    property bool searching: false
    readonly property int pages: doc.pageCount

    title: "PDF: " + path.split("/").pop()
    width: 1000; height: 760
    minimumWidth: 320; minimumHeight: 240
    visible: true
    color: "#141414"

    function url(p) { return "file://" + p.split("/").map(encodeURIComponent).join("/") }
    function refit() {
        if (doc.status !== PdfDocument.Ready || view.width < 50) return
        if (fit === "width") view.scaleToWidth(view.width - 24, view.height)
        else if (fit === "page") view.scaleToPage(view.width - 24, view.height - 16)
    }
    function zoom(f) { fit = ""; view.renderScale = Math.max(0.2, Math.min(8, view.renderScale * f)) }
    function page(n) { view.goToPage(Math.max(0, Math.min(pages - 1, n))) }
    function find(on) {
        searching = on
        if (on) { query.forceActiveFocus(); query.selectAll() } else { query.text = ""; view.forceActiveFocus() }
    }
    onRailChanged: later.restart()
    onFitChanged: later.restart()
    Timer { id: later; interval: 60; onTriggered: win.refit() }

    PdfDocument {
        id: doc
        source: win.url(win.path)
        onStatusChanged: {
            if (doc.status === PdfDocument.Ready) later.restart()
            else if (doc.status === PdfDocument.Error) Qt.exit(3)   // pdf-view then opens the file in Firefox
        }
        onPasswordRequired: Qt.exit(3)
    }

    component Btn: Rectangle {
        id: b
        property string t
        property string tip
        property int size: 15
        signal hit()
        width: Math.max(30, bt.implicitWidth + 16); height: 28; radius: 7
        color: ba.containsMouse ? "#3a3a3a" : "transparent"
        Text { id: bt; anchors.centerIn: parent; text: b.t; color: "#dcdcdc"; font { family: "Inter"; pixelSize: b.size; weight: Font.Medium } }
        MouseArea { id: ba; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: b.hit() }
        ToolTip { visible: ba.containsMouse && b.tip; delay: 500; text: b.tip; font { family: "Inter"; pixelSize: 12 }
            contentItem: Text { text: b.tip; color: "#e2e2e2"; font: parent.font }
            background: Rectangle { color: "#2b2b2b"; radius: 6; border { width: 1; color: "#26ffffff" } } }
    }

    Shortcut { sequences: ["B", "F9"]; enabled: !query.activeFocus && !num.activeFocus; onActivated: win.rail = !win.rail }
    Shortcut { sequences: ["Ctrl+F"]; onActivated: win.find(true) }
    Shortcut { sequences: ["Ctrl++", "Ctrl+="]; onActivated: win.zoom(1.15) }
    Shortcut { sequences: ["Ctrl+-"]; onActivated: win.zoom(1 / 1.15) }
    Shortcut { sequences: ["Ctrl+0"]; onActivated: { win.fit = ""; win.fit = "width" } }
    Shortcut { sequences: ["Ctrl+C"]; enabled: !query.activeFocus; onActivated: view.copySelectionToClipboard() }
    Shortcut { sequences: ["Ctrl+P"]; onActivated: Qt.exit(4) }
    Shortcut { sequences: ["Right", "PgDown", "Space"]; enabled: !query.activeFocus && !num.activeFocus; onActivated: win.page(view.currentPage + 1) }
    Shortcut { sequences: ["Left", "PgUp"]; enabled: !query.activeFocus && !num.activeFocus; onActivated: win.page(view.currentPage - 1) }
    Shortcut { sequences: ["Home"]; enabled: !query.activeFocus; onActivated: win.page(0) }
    Shortcut { sequences: ["End"]; enabled: !query.activeFocus; onActivated: win.page(win.pages - 1) }
    Shortcut { sequences: ["F11"]; onActivated: win.visibility = win.visibility === Window.FullScreen ? Window.Windowed : Window.FullScreen }
    Shortcut { sequences: ["Escape"]; onActivated: if (win.searching) win.find(false); else if (win.visibility === Window.FullScreen) win.visibility = Window.Windowed; else Qt.quit() }

    Rectangle {
        id: top
        width: parent.width; height: 40; color: "#1c1c1c"; z: 2
        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: "#14ffffff" }
        Rectangle {   // show or hide the strip
            id: left
            anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
            width: 32; height: 28; radius: 7; color: ra.containsMouse ? "#3a3a3a" : "transparent"
            Rectangle {
                anchors.centerIn: parent; width: 17; height: 13; radius: 3; color: "transparent"; border { width: 1.5; color: "#dcdcdc" }
                Rectangle { x: 3; y: 3; width: 3; height: 7; radius: 1; color: win.rail ? "#ff4d4d" : "#7a7a7a" }
            }
            MouseArea { id: ra; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.rail = !win.rail }
        }
        Text {
            anchors { left: left.right; leftMargin: 8; right: tools.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
            visible: !win.searching || win.width > 760
            text: win.title.slice(5); elide: Text.ElideMiddle
            color: "#ffffff"; font { family: "Inter"; pixelSize: 13; weight: Font.DemiBold }
        }
        Row {
            id: tools
            anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
            spacing: 2
            Rectangle {
                visible: win.searching; width: 190; height: 28; radius: 7; color: "#2b2b2b"; border { width: 1; color: "#26ffffff" }
                TextInput {
                    id: query
                    anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                    verticalAlignment: TextInput.AlignVCenter; clip: true; selectByMouse: true
                    color: "#ffffff"; selectionColor: "#4a2023"; font { family: "Inter"; pixelSize: 13 }
                    onAccepted: view.searchForward()
                    Text { visible: !query.text; anchors.verticalCenter: parent.verticalCenter; text: "Find"; color: "#7a7a7a"; font: query.font }
                }
            }
            Btn { visible: win.searching; t: "↑"; tip: "Previous"; onHit: view.searchBack() }
            Btn { visible: win.searching; t: "↓"; tip: "Next"; onHit: view.searchForward() }
            Btn { t: win.searching ? "✕" : "Search"; size: 13; tip: "Ctrl+F"; onHit: win.find(!win.searching) }
            Row {
                anchors.verticalCenter: parent.verticalCenter; leftPadding: 8; rightPadding: 8
                TextInput {
                    id: num
                    width: Math.max(18, implicitWidth); horizontalAlignment: TextInput.AlignRight
                    text: view.currentPage + 1; color: "#ffffff"; selectByMouse: true; selectionColor: "#4a2023"
                    validator: IntValidator { bottom: 1; top: 99999 }
                    font { family: "Inter"; pixelSize: 13 }
                    onAccepted: { win.page(parseInt(text) - 1); text = Qt.binding(() => view.currentPage + 1); view.forceActiveFocus() }
                }
                Text { text: " / " + win.pages; color: "#8b8b8b"; font { family: "Inter"; pixelSize: 13 } }
            }
            Btn { t: "−"; tip: "Zoom out, Ctrl+−"; onHit: win.zoom(1 / 1.15) }
            Btn { t: "+"; tip: "Zoom in, Ctrl++"; onHit: win.zoom(1.15) }
            Btn { t: win.fit === "page" ? "Fit width" : "Fit page"; size: 13; tip: "Fit to the window"; onHit: win.fit = win.fit === "page" ? "width" : "page" }
            Btn { t: "Print"; size: 13; tip: "Ctrl+P, opens in Firefox"; onHit: Qt.exit(4) }
        }
    }

    Rectangle {
        id: side
        anchors { top: top.bottom; bottom: parent.bottom; left: parent.left }
        width: win.rail ? 58 : 0
        color: "#1c1c1c"; clip: true; z: 1
        Behavior on width { NumberAnimation { duration: 120; easing.type: Easing.InOutSine } }
        onWidthChanged: later.restart()
        Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: "#14ffffff" }
        ListView {
            id: thumbs
            anchors { top: parent.top; bottom: parent.bottom; left: parent.left }
            width: 58; spacing: 8; clip: true
            header: Item { width: 1; height: 10 }
            footer: Item { width: 1; height: 10 }
            model: doc.status === PdfDocument.Ready ? doc.pageCount : 0
            onCountChanged: positionViewAtBeginning()
            Connections {
                target: view
                function onCurrentPageChanged() { thumbs.positionViewAtIndex(view.currentPage, ListView.Contain) }
            }
            delegate: Item {
                required property int index
                readonly property bool on: index === view.currentPage
                readonly property size pt: doc.pagePointSize(index)
                width: 58; height: box.height + 15
                Rectangle {
                    id: box
                    width: 38; height: Math.round(38 * parent.pt.height / Math.max(1, parent.pt.width))
                    anchors.horizontalCenter: parent.horizontalCenter
                    color: "white"; radius: 2
                    opacity: parent.on ? 1 : pa.containsMouse ? 0.85 : 0.55
                    PdfPageImage {
                        anchors.fill: parent
                        document: doc; currentFrame: index; asynchronous: true
                        sourceSize.width: 38 * Screen.devicePixelRatio * 1.5
                        smooth: true; mipmap: true
                    }
                }
                Rectangle { anchors { fill: box; margins: -2 } radius: 4; color: "transparent"; border { width: parent.on ? 2 : 0; color: "#ff4d4d" } }
                Text { anchors { horizontalCenter: parent.horizontalCenter; top: box.bottom; topMargin: 3 } text: index + 1; color: parent.on ? "#ffffff" : "#7a7a7a"; font { family: "Inter"; pixelSize: 9 } }
                MouseArea { id: pa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.page(index) }
            }
        }
    }

    PdfMultiPageView {
        id: view
        anchors { top: top.bottom; bottom: parent.bottom; left: side.right; right: parent.right; topMargin: 8; leftMargin: -8; rightMargin: 8 }
        document: doc
        searchString: query.text
        focus: true
        onWidthChanged: later.restart()
        onHeightChanged: if (win.fit === "page") later.restart()
        WheelHandler {
            acceptedModifiers: Qt.ControlModifier
            onWheel: e => win.zoom(Math.pow(1.0012, e.angleDelta.y))
        }
    }
}
