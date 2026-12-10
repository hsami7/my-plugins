import QtQuick
import qs.Commons
import "../components"

// A short banner: an agent finished, a server came back. Click to jump there.
Item {
  id: root
  property var island
  property var info: null
  property bool shown: false

  readonly property int pad: Style.space(14)
  implicitHeight: Style.space(62)
  height: implicitHeight

  opacity: shown ? 1 : 0
  visible: opacity > 0.01
  Behavior on opacity { NumberAnimation { duration: Style.duration(root.shown ? 200 : 110); easing.type: Easing.OutCubic } }

  // Keep the last banner while it fades out.
  property var last: null
  property real batteryRingVal: 0
  property real badgeScale: 1
  onInfoChanged: {
    if (!info) return
    last = info
    var target = info.ring !== undefined ? info.ring : (info.percent || 0) / 100
    if (String(info.level || "").indexOf("battery") === 0 || info.ring !== undefined) {
      // The ring sweeps in: from empty when charging, otherwise from where it is.
      batteryRingVal = info.level === "battery-in" || info.ring !== undefined ? 0 : Math.max(0, Math.min(1, target))
      badgeScale = 0.95
      Qt.callLater(function() {
        batteryRingVal = Math.max(0, Math.min(1, target))
        badgeScale = 1
      })
    } else {
      badgeScale = 1
    }
  }
  readonly property var d: info || last || ({})
  readonly property bool isBattery: String(d.level || "").indexOf("battery") === 0
  // Battery and prayer banners: a ring around the glyph and a bold value on the right.
  readonly property bool hasRing: isBattery || d.ring !== undefined

  Rectangle {
    id: badge
    anchors.left: parent.left
    anchors.leftMargin: root.pad
    anchors.verticalCenter: parent.verticalCenter
    anchors.verticalCenterOffset: Style.space(2)
    width: Style.space(34); height: width; radius: width / 2
    color: Qt.rgba(1, 1, 1, 0.07)
    border.width: root.hasRing ? 0 : 1
    border.color: Qt.rgba(1, 1, 1, 0.1)
    scale: root.badgeScale
    Behavior on scale { NumberAnimation { duration: Style.duration(220); easing.type: Easing.OutCubic } }

    Ring {
      anchors.centerIn: parent
      visible: root.hasRing
      size: badge.width
      thickness: 2.5
      value: root.batteryRingVal
      color: root.d.color || root.island.good
      animated: true
    }

    Rectangle {
      anchors.fill: parent
      visible: !!root.d.art
      radius: width / 2
      clip: true
      color: "transparent"
      Image {
        anchors.fill: parent
        source: root.d.art || ""
        fillMode: Image.PreserveAspectCrop
        sourceSize.width: 80; sourceSize.height: 80
        asynchronous: true
      }
    }
    AgentIcon {
      anchors.centerIn: parent
      visible: !!root.d.icon
      size: Style.space(20)
      source: root.island.iconUrl(root.d.icon)
      fallback: root.d.name ? root.d.name.charAt(0) : "?"
      color: root.d.color || "#fff"
    }
    PlainText {
      anchors.centerIn: parent
      visible: !root.d.icon && !root.d.art
      text: root.d.glyph ? root.d.glyph : root.d.level === "recovered" ? "\u{F05E0}" : root.d.level === "timer" ? "\u{F051F}" : root.d.level === "track" ? "\u{F075A}" : (root.d.level === "bt" || root.d.level === "btlow") ? "\u{F02CB}" : "\u{F048B}"
      color: root.d.color || root.island.good
      font.pixelSize: Style.font.heading
    }
  }

  Column {
    anchors.left: badge.right
    anchors.leftMargin: Style.space(12)
    anchors.right: check.left
    anchors.rightMargin: Style.space(8)
    anchors.verticalCenter: badge.verticalCenter
    spacing: Style.space(2)

    PlainText {
      width: parent.width
      font.bold: true
      font.pixelSize: Style.font.subtitle
      text: root.d.titleKey ? root.island.tr(root.d.titleKey).arg(root.d.name || "") : (root.d.title || "")
    }
    PlainText {
      width: parent.width
      color: root.island.subtle
      font.pixelSize: Style.font.bodySmall
      text: {
        var parts = []
        if (root.d.level === "done") {
          if (root.d.project) parts.push(root.d.project)
          if (root.d.message) parts.push(root.d.message)
          return parts.join("  ·  ")
        }
        if (root.d.project && root.d.level !== "done") parts.push(root.d.project)
        var h = root.island.hostLabel(root.d.host)
        if (root.d.under) parts.push(root.d.under)
        else if (h) parts.push(h)
        if (root.d.message) parts.push(root.d.message)
        return parts.join("  ·  ")
      }
    }
  }

  PlainText {
    id: check
    anchors.right: parent.right
    anchors.rightMargin: root.pad + Style.space(2)
    anchors.verticalCenter: badge.verticalCenter
    text: root.d.side ? root.d.side : root.isBattery ? (root.d.percent >= 0 ? root.d.percent + "%" : "") : root.d.level === "privacy" ? "" : root.d.level === "track" ? "\u{F075A}" : root.d.level === "timer" ? "\u{F009E}" : root.d.level === "btlow" ? "\u{F12A1}" : root.d.level === "bt" ? "\u{F00B0}" : "\u{F012C}"
    color: root.d.color || root.island.good
    font.pixelSize: root.hasRing ? Style.font.subtitle : Style.font.heading
    font.bold: root.hasRing
  }
}
