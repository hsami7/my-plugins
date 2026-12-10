import QtQuick
import qs.Commons
import "../components"
import "../IslandModel.js" as Model

// The closed island, in the bar's middle.
//   left    what's live (island.primary): the agent's mark with its spinner
//           around it, the event / prayer / timer glyph, or the artwork
//   middle  the time; only something time-critical takes its place
//           ("Needs you", a countdown, "Standup in 8m", "Asr in 12m")
//   right   privacy icons only (camera / mic / screen / location), and only
//           while something is actually using them: the clock stays clean
// Further activities split off as bubbles (Bubble.qml).
Item {
  id: root
  property var island
  property bool shown: true

  readonly property var agents: island.agentService
  readonly property var p: island.primary
  readonly property string kind: p.kind
  readonly property var agent: p.agent || null
  readonly property int pad: Style.space(12)
  readonly property int iconSize: Math.round(height * 0.56)
  readonly property bool motion: Style.duration(100) > 0

  opacity: shown ? 1 : 0
  visible: opacity > 0.01
  Behavior on opacity { NumberAnimation { duration: Style.duration(root.shown ? 180 : 100); easing.type: Easing.OutCubic } }

  // ---------------------------------------------------------- left

  Item {
    id: left
    anchors.left: parent.left
    anchors.leftMargin: root.pad
    anchors.verticalCenter: parent.verticalCenter
    // The timer lives on the right (ring + countdown), so the left stays free.
    width: root.kind === "idle" || root.kind === "timer" ? 0 : root.iconSize * 1.3
    height: root.iconSize

    AgentIcon {
      id: agentMark
      anchors.centerIn: parent
      visible: !!root.agent
      size: root.iconSize * 0.82
      source: root.agent ? root.island.iconUrl(root.agent.icon) : ""
      fallback: root.agent ? root.agent.short.charAt(0) : ""
      color: root.agent ? root.agent.color : "#fff"
    }
    // Working: the spinner turns around the agent's own mark.
    Spinner {
      anchors.centerIn: agentMark
      visible: root.kind === "working" && root.shown
      size: root.iconSize * 1.3
      thickness: 1.5
      color: root.agent ? root.agent.color : root.island.accent
    }
    Rectangle {
      visible: root.kind === "attention"
      anchors.centerIn: agentMark
      width: root.iconSize * 1.3; height: width; radius: width / 2
      color: "transparent"
      border.width: 1.5
      border.color: root.island.warn
    }

    PlainText {
      anchors.centerIn: parent
      visible: root.kind === "event" || root.kind === "prayer"
      text: root.kind === "prayer" ? "\u{F1827}" : "\u{F00ED}"
      color: root.kind === "prayer" ? root.island.prayerColor
        : root.p.event ? root.p.event.color : root.island.accent
      font.pixelSize: Style.font.subtitle
    }

    Rectangle {
      visible: root.kind === "music"
      width: root.iconSize; height: root.iconSize
      anchors.centerIn: parent
      radius: Style.space(4)
      color: root.island.faint
      clip: true
      Image {
        anchors.fill: parent
        source: root.kind === "music" && root.island.player ? (root.island.player.trackArtUrl || "") : ""
        fillMode: Image.PreserveAspectCrop
        sourceSize.width: 64; sourceSize.height: 64
        asynchronous: true
      }
    }
  }

  // ---------------------------------------------------------- right
  // Privacy only: camera / mic / screen / location, shown while one is in
  // use. The clock is the island; no Wi-Fi, sound or battery here.
  Rectangle {
    id: privacyPill
    readonly property var privacy: root.island.privacyService
    readonly property var kinds: privacy.kinds.filter(function(k) { return privacy.use[k].length > 0 }).slice(0, 2)

    anchors.right: parent.right
    anchors.rightMargin: root.pad
    anchors.verticalCenter: parent.verticalCenter
    height: root.iconSize
    visible: kinds.length > 0
    width: visible ? privacyRow.implicitWidth + Style.space(12) : 0
    radius: height / 2
    color: Qt.rgba(1, 1, 1, 0.09)

    Row {
      id: privacyRow
      anchors.centerIn: parent
      spacing: Style.space(5)
      Repeater {
        model: privacyPill.kinds
        PlainText {
          text: Model.PRIVACY[modelData].glyph
          color: Model.PRIVACY[modelData].color
          font.pixelSize: Style.font.bodySmall
        }
      }
    }
  }

  // Music bars / the timer's ring: their own slot left of the privacy pill,
  // so the clock text always ends before them and never runs underneath.
  // Also the countdowns: the timer's "4:59" next to its ring, a meeting's
  // "in 8m" (its own text, so a long title can't elide it away).
  Item {
    id: extras
    readonly property bool hasBars: root.kind === "music"
    readonly property bool hasRing: root.kind === "timer" && root.island.timerService.kind === "timer"
    readonly property string count: {
      var isl = root.island
      if (root.kind === "timer") return isl.timerService.label
      if (root.kind === "event" && root.p.event) {
        var mins = Math.round((root.p.event.start - isl.clock.getTime()) / 60000)
        return mins > 0 ? isl.tr("cal.inShort").arg(mins) : isl.tr("cal.now")
      }
      return ""
    }
    readonly property bool used: hasBars || hasRing || count !== ""
    anchors.right: privacyPill.left
    anchors.rightMargin: used ? Style.space(privacyPill.visible ? 6 : 0) : 0
    anchors.verticalCenter: parent.verticalCenter
    width: hasBars ? bars.implicitWidth : (count !== "" ? countText.implicitWidth : 0) + (hasRing ? root.iconSize * 0.9 + Style.space(5) : 0)
    height: root.iconSize
  }

  PlainText {
    id: countText
    visible: extras.count !== ""
    anchors.right: extras.right
    anchors.verticalCenter: parent.verticalCenter
    text: extras.count
    font.pixelSize: Style.font.bodySmall
    font.bold: true
    font.features: { "tnum": 1 }
    color: root.kind === "timer" ? (root.island.timerService.running ? root.island.textColor : root.island.subtle)
      : root.p.event ? root.p.event.color : root.island.accent
  }

  Row {
    id: bars
    visible: root.kind === "music"
    anchors.right: extras.right
    anchors.verticalCenter: parent.verticalCenter
    spacing: Style.space(2)
    Repeater {
      model: 4
      Rectangle {
        width: Style.space(2.5)
        radius: width / 2
        anchors.verticalCenter: parent.verticalCenter
        color: root.island.accent
        height: root.iconSize * 0.45
        SequentialAnimation on height {
          running: root.kind === "music" && root.shown && root.motion
          loops: Animation.Infinite
          NumberAnimation { to: root.iconSize * (0.55 + 0.4 * ((index * 37) % 10) / 10); duration: 260 + index * 70; easing.type: Easing.InOutSine }
          NumberAnimation { to: root.iconSize * 0.25; duration: 300 + index * 50; easing.type: Easing.InOutSine }
        }
      }
    }
  }

  // The timer's ring empties as it runs.
  Ring {
    visible: extras.hasRing
    anchors.left: extras.left
    anchors.verticalCenter: parent.verticalCenter
    size: root.iconSize * 0.9
    thickness: 2
    value: root.island.timerService.progress
    color: root.island.timerService.running ? root.island.accent : root.island.subtle
    animated: false
  }

  // ---------------------------------------------------------- middle

  TextMetrics {
    id: fullMetrics
    font: middle.font
    text: root.island.clock.toLocaleString(root.island.locale, root.island.clockFormat)
  }

  PlainText {
    id: middle
    anchors.left: left.right
    anchors.right: extras.left
    anchors.leftMargin: Style.space(4)
    anchors.rightMargin: Style.space(6)
    anchors.verticalCenter: parent.verticalCenter
    horizontalAlignment: Text.AlignHCenter
    font.pixelSize: Style.font.body
    font.bold: true
    font.features: { "tnum": 1 }
    color: root.kind === "attention" ? root.island.warn : root.island.textColor
    text: {
      var isl = root.island
      if (!root.agent && root.kind === "attention") return ""
      if (root.kind === "attention") {
        return root.agent.attention && root.agent.attention.level === "permission"
          ? isl.tr("compact.permission") : isl.tr("compact.needsYou")
      }
      // A meeting: its title here, its countdown on the right.
      if (root.kind === "event") return root.p.event.title
      if (root.kind === "prayer") {
        var pm = Math.max(1, Math.round((root.p.prayer.at - isl.clock.getTime()) / 60000))
        return isl.tr("prayer.inMinutes").arg(root.p.prayer.name).arg(pm)
      }
      // Agents working, music, nothing at all: the time stays in the middle,
      // shortened to just the time when the sides need the room.
      var room = root.width - root.pad * 2 - left.width - privacyPill.width - extras.width - Style.space(16)
      return fullMetrics.advanceWidth <= room ? fullMetrics.text
        : isl.clock.toLocaleTimeString(isl.locale, isl.locale.timeFormat(Locale.ShortFormat))
    }
  }
}
