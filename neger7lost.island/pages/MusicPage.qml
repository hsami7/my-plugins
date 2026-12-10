import QtQuick
import qs.Commons
import "../components"

// Media: one card, in the same style as the card on Home. Artwork on the
// left, title and artist beside it, a thin progress line, and the controls
// in a row underneath. The headset's battery is a card below, when connected.
Item {
  id: root
  property var island
  readonly property var p: island.player

  readonly property bool hasHeadset: island.showHeadset && !!island.headset
  readonly property int cardH: Style.space(p ? 178 : 52)
  implicitHeight: cardH + (hasHeadset ? Style.space(60) : 0)

  // MPRIS position only updates when asked.
  Timer {
    interval: 1000
    repeat: true
    running: root.visible && !!root.p && root.p.isPlaying
    onTriggered: if (root.p) root.p.positionChanged()
  }

  function mmss(sec) {
    var s = Math.max(0, Math.floor(sec || 0))
    var h = Math.floor(s / 3600)
    var m = Math.floor(s / 60) % 60
    s = s % 60
    var mm = h > 0 ? (m < 10 ? "0" : "") + m : String(m)
    return (h > 0 ? h + ":" : "") + mm + ":" + (s < 10 ? "0" : "") + s
  }

  // Nothing playing.
  Column {
    visible: !root.p
    y: Style.space(4)
    spacing: Style.space(2)
    PlainText {
      text: "\u{F075A}  " + root.island.tr("music.nothing")
      font.bold: true
      font.pixelSize: Style.font.subtitle
    }
    PlainText {
      text: root.island.tr("music.hint")
      color: root.island.subtle
      font.pixelSize: Style.font.caption
    }
  }

  // The player card.
  Rectangle {
    id: card
    visible: !!root.p
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    height: root.cardH
    radius: Style.space(20)
    color: Qt.rgba(1, 1, 1, 0.07)
    clip: true

    Rectangle {
      id: art
      x: Style.space(12)
      y: Style.space(12)
      width: Style.space(96); height: width
      radius: Style.space(14)
      color: Qt.rgba(1, 1, 1, 0.08)
      clip: true
      Image {
        anchors.fill: parent
        source: root.p ? (root.p.trackArtUrl || "") : ""
        fillMode: Image.PreserveAspectCrop
        sourceSize.width: 240; sourceSize.height: 240
        asynchronous: true
      }
      PlainText {
        anchors.centerIn: parent
        visible: !root.p || !root.p.trackArtUrl
        text: "\u{F075A}"
        font.pixelSize: Style.font.display
        color: root.island.subtle
      }
    }

    Column {
      anchors.left: art.right
      anchors.leftMargin: Style.space(12)
      anchors.right: parent.right
      anchors.rightMargin: Style.space(12)
      anchors.top: art.top
      anchors.topMargin: Style.space(2)
      spacing: Style.space(2)
      PlainText {
        width: parent.width
        text: root.p ? (root.p.trackTitle || root.p.identity || "") : ""
        font.bold: true
        font.pixelSize: Style.font.bodySmall
      }
      PlainText {
        width: parent.width
        visible: text !== ""
        color: root.island.subtle
        font.pixelSize: Style.font.caption
        text: root.p ? (root.p.trackArtist || "") : ""
      }
      PlainText {
        width: parent.width
        visible: text !== ""
        color: root.island.subtle
        font.pixelSize: Style.font.caption - 1
        text: root.p && root.p.identity && root.p.identity !== root.p.trackTitle ? root.p.identity : ""
      }
    }

    // Progress: a thin line with the times under it.
    Rectangle {
      id: track
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.leftMargin: Style.space(12)
      anchors.rightMargin: Style.space(12)
      y: Style.space(120)
      height: Style.space(4)
      radius: height / 2
      color: Qt.rgba(1, 1, 1, 0.14)
      visible: !!root.p && root.p.lengthSupported && root.p.length > 0
      Rectangle {
        height: parent.height
        radius: height / 2
        width: root.p && root.p.length > 0 ? parent.width * Math.min(1, root.p.position / root.p.length) : 0
        color: root.island.textColor
      }
      MouseArea {
        anchors.fill: parent
        anchors.margins: -Style.space(8)
        enabled: !!root.p && root.p.canSeek
        cursorShape: Qt.PointingHandCursor
        onClicked: function(m) { root.p.position = root.p.length * Math.max(0, Math.min(1, (m.x - Style.space(8)) / track.width)) }
      }
    }
    PlainText {
      x: track.x
      y: track.y + Style.space(8)
      visible: track.visible
      text: root.p ? root.mmss(root.p.position) : ""
      color: root.island.subtle
      font.pixelSize: Style.font.caption - 1
      font.features: { "tnum": 1 }
    }
    PlainText {
      anchors.right: track.right
      y: track.y + Style.space(8)
      visible: track.visible
      text: root.p ? "-" + root.mmss(Math.max(0, root.p.length - root.p.position)) : ""
      color: root.island.subtle
      font.pixelSize: Style.font.caption - 1
      font.features: { "tnum": 1 }
    }

    // Controls: previous, play (white), next.
    Row {
      anchors.horizontalCenter: parent.horizontalCenter
      y: Style.space(132)
      spacing: Style.space(26)

      // Inline component: colors and actions come from the caller.
      component Btn: Rectangle {
        id: btn
        property string glyph: ""
        property bool enabledState: true
        property bool primary: false
        property color ink: "#ffffff"
        signal activated()
        width: primary ? Style.space(44) : Style.space(34)
        height: width
        radius: width / 2
        color: primary ? ink : "transparent"
        opacity: enabledState ? 1 : 0.35
        PlainText {
          anchors.centerIn: parent
          text: btn.glyph
          color: btn.primary ? "#111111" : btn.ink
          font.pixelSize: btn.primary ? Style.font.heading : Style.font.subtitle
        }
        MouseArea {
          anchors.fill: parent
          enabled: btn.enabledState
          cursorShape: Qt.PointingHandCursor
          onClicked: btn.activated()
        }
      }

      Btn {
        ink: root.island.textColor
        glyph: "\u{F04AE}"
        enabledState: !!root.p && root.p.canGoPrevious
        onActivated: root.p.previous()
      }
      Btn {
        primary: true
        ink: root.island.textColor
        glyph: root.p && root.p.isPlaying ? "\u{F03E4}" : "\u{F040A}"
        enabledState: !!root.p && root.p.canTogglePlaying
        onActivated: root.p.togglePlaying()
      }
      Btn {
        ink: root.island.textColor
        glyph: "\u{F04AD}"
        enabledState: !!root.p && root.p.canGoNext
        onActivated: root.p.next()
      }
    }
  }

  // The Bluetooth headset and its battery.
  Rectangle {
    visible: root.hasHeadset
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.bottom: parent.bottom
    height: Style.space(48)
    radius: Style.space(14)
    color: Qt.rgba(1, 1, 1, 0.06)
    readonly property int pct: root.island.headsetBattery
    readonly property color c: pct < 0 ? root.island.subtle : pct <= root.island.lowBattery ? root.island.bad : pct <= 35 ? root.island.warn : root.island.good
    Ring {
      id: hsRing
      x: Style.space(10)
      anchors.verticalCenter: parent.verticalCenter
      size: Style.space(32)
      thickness: Style.space(3)
      value: parent.pct >= 0 ? parent.pct / 100 : 0
      color: parent.c
      label: ""
    }
    PlainText {
      anchors.centerIn: hsRing
      text: "\u{F02CB}"
      font.pixelSize: Style.font.bodySmall
    }
    Column {
      anchors.left: hsRing.right
      anchors.leftMargin: Style.space(10)
      anchors.verticalCenter: parent.verticalCenter
      spacing: Style.space(1)
      PlainText {
        text: root.island.headsetName
        font.bold: true
        font.pixelSize: Style.font.bodySmall
      }
      PlainText {
        text: parent.parent.pct >= 0 ? root.island.tr("bt.battery").arg(parent.parent.pct) : root.island.tr("bt.connectedShort")
        color: parent.parent.c
        font.pixelSize: Style.font.caption
      }
    }
  }
}
