import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Scope {
  id: card

  required property string runtimeDir
  property string reqId: ""
  property string ask: ""
  property var lines: []
  property bool seenEnd: false
  property bool settled: false
  property int sel: 0
  readonly property bool open: reqId !== ""
  readonly property bool canAllow: seenEnd && settled

  readonly property color fg: Commons.Color.menu.text
  readonly property int pad: Style.spacing.panelPadding

  // With blockLoading alone, a new path returns the previous file's text.
  FileView {
    id: reqFile
    blockAllReads: true
    printErrors: false
  }

  function show(id) {
    if (!/^[0-9]+$/.test(id)) return "no"
    if (open) return "busy"
    reqFile.path = ""
    reqFile.path = card.runtimeDir + "/approve." + id + ".json"
    var r
    try { r = JSON.parse(reqFile.text()) } catch (e) { return "no" }
    if (!r || typeof r.ask !== "string" || typeof r.deadline !== "number" || !Array.isArray(r.lines)
        || r.lines.length === 0 || !r.lines.every(function(l) { return typeof l === "string" })) return "no"
    var left = r.deadline - Date.now()
    if (left <= 0) return "no"
    ask = r.ask
    lines = r.lines
    seenEnd = false
    settled = false
    sel = 0
    flick.contentY = 0
    reqId = id
    expire.interval = left
    expire.restart()
    return "ok"
  }

  function close(id) {
    if (reqId === id) { expire.stop(); reqId = ""; lines = [] }
  }

  Timer {
    id: expire
    onTriggered: card.answer("timeout")
  }

  function answer(a) {
    if (!open) return
    expire.stop()
    var path = card.runtimeDir + "/approve." + reqId + ".answer"
    reqId = ""
    lines = []
    Quickshell.execDetached(["sh", "-c", 'printf "%s\\n" "$2" >"$1.tmp" && mv "$1.tmp" "$1"', "sh", path, a])
  }

  function pick(i) {
    if (i === 1 && !canAllow) return
    answer(i === 1 ? "allow" : "deny")
  }

  function scrollBy(dy) {
    flick.contentY = Math.max(0, Math.min(flick.contentY + dy, Math.max(0, flick.contentHeight - flick.height)))
  }

  Timer {
    id: settle
    interval: 700
    onTriggered: { card.settled = true; flick.check() }
  }
  function unsettle() {
    settled = false
    sel = 0
    if (win.contentRevealed) settle.restart()
  }

  OverlayWindow {
    id: win
    shown: card.open
    WlrLayershell.namespace: "glitch-approve"
    onContentRevealedChanged: if (contentRevealed) card.unsettle(); else card.settled = false

    Rectangle {
      anchors.fill: parent
      color: Commons.Color.menu.scrim
      MouseArea { anchors.fill: parent; onClicked: card.answer("deny") }
    }

    Rectangle {
      id: box
      // OverlayWindow mirrors the card for right-to-left UI languages.
      LayoutMirroring.enabled: false
      LayoutMirroring.childrenInherit: true
      width: Math.min(Style.space(760), win.width - Style.gapsOut * 4)
      height: Math.min(head.height + flick.contentHeight + buttons.height + card.pad * 2 + Style.spacing.md * 4,
                       Math.round(win.height * 0.8))
      anchors.centerIn: parent
      radius: Style.cornerRadius
      color: Commons.Color.menu.background
      border.color: Commons.Color.menu.border
      border.width: Math.max(1, Style.space(2))

      MouseArea { anchors.fill: parent; onClicked: {} }

      Item {
        anchors.fill: parent
        focus: card.open
        Keys.onPressed: function(e) {
          var line = Style.font.body * 1.4
          if (e.key === Qt.Key_Escape) card.answer("deny")
          else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) card.pick(card.sel)
          else if (e.key === Qt.Key_Left || e.key === Qt.Key_Backtab) card.sel = 0
          else if (e.key === Qt.Key_Right || e.key === Qt.Key_Tab) card.sel = card.canAllow ? 1 : 0
          else if (e.key === Qt.Key_Down) card.scrollBy(line)
          else if (e.key === Qt.Key_Up) card.scrollBy(-line)
          else if (e.key === Qt.Key_PageDown) card.scrollBy(flick.height - line)
          else if (e.key === Qt.Key_PageUp) card.scrollBy(-(flick.height - line))
          else if (e.key === Qt.Key_End) card.scrollBy(flick.contentHeight)
          else if (e.key === Qt.Key_Home) card.scrollBy(-flick.contentHeight)
          else card.unsettle()
          e.accepted = true
        }
      }

      Column {
        id: head
        x: card.pad
        y: card.pad
        width: box.width - card.pad * 2
        spacing: Style.spacing.xs
        Text {
          width: parent.width
          textFormat: Text.PlainText
          wrapMode: Text.Wrap
          text: "glitch · " + card.ask
          color: card.fg
          font.family: Style.font.family
          font.pixelSize: Style.font.title
        }
        Text {
          textFormat: Text.PlainText
          text: card.lines.length + (card.lines.length === 1 ? " line" : " lines") + " · spaces show as ·"
          color: card.fg
          opacity: 0.5
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }
      }

      Flickable {
        id: flick
        x: card.pad
        y: head.y + head.height + Style.spacing.md * 2
        width: box.width - card.pad * 2
        height: box.height - y - buttons.height - card.pad - Style.spacing.md * 2
        contentWidth: width
        contentHeight: body.height
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        function check() {
          if (card.open && win.contentRevealed && height > 0 && contentY + height >= contentHeight - 1) card.seenEnd = true
        }
        function relayout() {
          if (contentY + height < contentHeight - 1) { card.seenEnd = false; card.sel = 0 }
          check()
        }
        onContentYChanged: check()
        onHeightChanged: relayout()
        onContentHeightChanged: relayout()

        Column {
          id: body
          width: flick.width
          spacing: Style.spacing.xxs
          Repeater {
            model: card.lines
            Row {
              required property string modelData
              required property int index
              spacing: Style.spacing.md
              Text {
                width: gutter.width
                horizontalAlignment: Text.AlignRight
                textFormat: Text.PlainText
                text: index + 1
                color: card.fg
                opacity: 0.35
                font.family: Style.font.family
                font.pixelSize: Style.font.body
              }
              Text {
                width: body.width - gutter.width - Style.spacing.md
                textFormat: Text.PlainText
                wrapMode: Text.WrapAnywhere
                text: modelData
                color: card.fg
                font.family: Style.font.family
                font.pixelSize: Style.font.body
              }
            }
          }
        }
        TextMetrics {
          id: gutter
          font.family: Style.font.family
          font.pixelSize: Style.font.body
          text: String(card.lines.length).replace(/./g, "0")
        }
      }

      Rectangle {
        visible: flick.contentHeight > flick.height
        x: flick.x + flick.width + Math.round(card.pad / 2) - 1
        width: 2
        radius: 1
        color: card.fg
        opacity: 0.3
        y: flick.y + (flick.contentHeight > 0 ? flick.contentY / flick.contentHeight * flick.height : 0)
        height: flick.contentHeight > 0 ? flick.height * Math.min(1, flick.height / flick.contentHeight) : 0
      }

      Row {
        id: buttons
        anchors.right: parent.right
        anchors.rightMargin: card.pad
        anchors.bottom: parent.bottom
        anchors.bottomMargin: card.pad
        spacing: Style.spacing.md

        Text {
          anchors.verticalCenter: parent.verticalCenter
          visible: !card.seenEnd
          textFormat: Text.PlainText
          text: "scroll to the end to allow"
          color: card.fg
          opacity: 0.7
          font.family: Style.font.family
          font.pixelSize: Style.font.bodySmall
        }

        Repeater {
          model: ["Deny", "Allow once"]
          Rectangle {
            required property string modelData
            required property int index
            readonly property bool live: index === 0 || card.canAllow
            readonly property bool cursor: card.sel === index
            width: label.implicitWidth + Style.spacing.rowPaddingX * 2
            height: label.implicitHeight + Style.spacing.md * 2
            radius: Style.cornerRadius
            color: cursor ? Commons.Color.menu.selectedBackground : "transparent"
            border.color: Commons.Color.menu.selectedText
            border.width: cursor ? Math.max(1, Style.space(2)) : 0
            opacity: live ? 1 : 0.35
            Text {
              id: label
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: modelData
              color: parent.cursor ? Commons.Color.menu.selectedText : card.fg
              font.family: Style.font.family
              font.pixelSize: Style.font.body
            }
            MouseArea {
              anchors.fill: parent
              enabled: parent.live
              cursorShape: Qt.PointingHandCursor
              onClicked: card.pick(index)
            }
          }
        }
      }
    }
  }
}
