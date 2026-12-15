import QtQuick
import Quickshell
import qs.Commons
import "../components"

// A second (or third) live activity, split off beside the island as a small
// droplet: an agent at work or waiting, the timer, the music.
// It slides out from under the island and back in when it ends.
Item {
  id: root
  property var island
  property var activity: null      // { kind, agent? } or null
  property real anchorX: 0         // the island edge it grows out of
  property int side: 1             // 1 right, -1 left
  property real size: 26

  readonly property bool want: !!activity && island.mode === "compact"
  property var shownActivity: null
  onActivityChanged: if (activity) shownActivity = activity
  readonly property var a: shownActivity || ({ kind: "" })
  readonly property real gap: Style.space(10)

  width: size
  height: size
  y: 1
  x: want ? (side > 0 ? anchorX + gap : anchorX - gap - size) : (side > 0 ? anchorX - size : anchorX)
  opacity: want ? 1 : 0
  scale: want ? 1 : 0.96
  visible: opacity > 0.01

  Behavior on x { NumberAnimation { duration: root.island.motionTime(root.want ? 270 : 175); easing.type: Easing.OutBack; easing.overshoot: root.island.bounce } }
  // A taper between the two surfaces while the disc separates.
  Rectangle {
    readonly property real distance: Math.abs(root.x + root.size / 2 - root.anchorX)
    visible: distance < root.size / 2 + root.gap && root.island.mode === "compact"
    width: distance + root.size * 0.35
    height: root.size * 0.72 * Math.max(0, 1 - distance / (root.size / 2 + root.gap))
    radius: height / 2
    x: root.side > 0 ? root.size / 2 - width : root.size / 2
    anchors.verticalCenter: parent.verticalCenter
    color: root.island.islandColor
  }
  Behavior on opacity { NumberAnimation { duration: Style.duration(root.want ? 200 : 140); easing.type: Easing.OutCubic } }
  Behavior on scale { NumberAnimation { duration: Style.duration(200); easing.type: Easing.OutCubic } }

  Rectangle {
    id: disc
    anchors.fill: parent
    radius: width / 2
    color: root.island.islandColor
    border.width: 1
    border.color: root.a.kind === "attention" ? root.island.warn : Qt.rgba(1, 1, 1, 0.08)
    scale: mouse.containsMouse ? 1.08 : 1
    Behavior on scale { NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic } }

    // agent
    AgentIcon {
      anchors.centerIn: parent
      visible: root.a.kind === "working" || root.a.kind === "attention"
      size: root.size * 0.5
      source: root.a.agent ? root.island.iconUrl(root.a.agent.icon) : ""
      fallback: root.a.agent ? root.a.agent.short.charAt(0) : ""
      color: root.a.agent ? root.a.agent.color : "#fff"
    }
    Spinner {
      anchors.centerIn: parent
      visible: root.a.kind === "working" && root.want && root.island.displayed
      size: root.size - 4
      thickness: 1.5
      color: root.a.agent ? root.a.agent.color : root.island.accent
    }

    // timer: a ring that empties
    Ring {
      anchors.centerIn: parent
      visible: root.a.kind === "timer"
      size: root.size - 6
      thickness: 2
      value: root.island.timerService.kind === "timer" ? root.island.timerService.progress : 1
      color: root.island.timerService.running ? root.island.accent : root.island.subtle
      label: ""
      animated: false
    }
    PlainText {
      anchors.centerIn: parent
      visible: root.a.kind === "timer"
      text: root.island.timerService.running ? "\u{F051F}" : "\u{F03E4}"
      font.pixelSize: Math.round(root.size * 0.36)
      color: root.island.textColor
    }

    // a meeting or a prayer coming up: its glyph, a ring that fills as it nears
    Ring {
      anchors.centerIn: parent
      visible: root.a.kind === "event" || root.a.kind === "prayer"
      size: root.size - 6
      thickness: 2
      readonly property real at: root.a.kind === "event" && root.a.event ? root.a.event.start : root.a.kind === "prayer" && root.a.prayer ? root.a.prayer.at : 0
      value: at ? Math.max(0, Math.min(1, 1 - (at - root.island.clock.getTime()) / (15 * 60000))) : 0
      color: root.a.kind === "prayer" ? root.island.prayerColor : (root.a.event ? root.a.event.color : root.island.accent)
      label: ""
      animated: false
    }
    PlainText {
      anchors.centerIn: parent
      visible: root.a.kind === "event" || root.a.kind === "prayer"
      text: root.a.kind === "prayer" ? "\u{F1827}" : "\u{F00ED}"
      font.pixelSize: Math.round(root.size * 0.4)
      color: root.island.textColor
    }

    // headset: its battery as a ring around headphones
    Ring {
      anchors.centerIn: parent
      visible: root.a.kind === "headset"
      size: root.size - 6
      thickness: 2
      readonly property int pct: root.island.headsetBattery
      value: pct >= 0 ? pct / 100 : 0
      color: pct < 0 ? root.island.subtle : pct <= root.island.lowBattery ? root.island.bad : pct <= 35 ? root.island.warn : root.island.good
      label: ""
      animated: false
    }
    PlainText {
      anchors.centerIn: parent
      visible: root.a.kind === "headset"
      text: "\u{F02CB}"
      font.pixelSize: Math.round(root.size * 0.4)
      color: root.island.textColor
    }

    // music: the artwork, round
    Artwork {
      anchors.centerIn: parent
      visible: root.a.kind === "music"
      width: root.size - 6; height: width; radius: width / 2
      color: root.island.faint
      clip: true
      Image {
        anchors.fill: parent
        source: root.a.kind === "music" && root.island.player ? (root.island.player.trackArtUrl || "") : ""
        fillMode: Image.PreserveAspectCrop
        sourceSize.width: 64; sourceSize.height: 64
        asynchronous: true
      }
      PlainText {
        anchors.centerIn: parent
        visible: !root.island.musicPlaying || !root.island.player || !root.island.player.trackArtUrl
        text: root.island.musicPlaying ? "\u{F075A}" : "\u{F040A}"
        style: Text.Outline
        styleColor: "#111"
      }
      RotationAnimator on rotation {
        from: 0; to: 360; duration: 9000
        loops: Animation.Infinite
        running: root.a.kind === "music" && root.island.musicPlaying && root.want && root.island.displayed && Style.duration(100) > 0
      }
    }
  }

  MouseArea {
    id: mouse
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    acceptedButtons: Qt.LeftButton | Qt.MiddleButton
    onClicked: function(e) {
      var k = root.a.kind
      if (e.button === Qt.MiddleButton) {
        if (k === "music" && root.island.player && root.island.player.canTogglePlaying) root.island.player.togglePlaying()
        else if (k === "timer") root.island.timerService.toggle()
        return
      }
      // An agent: open its own window (T3 Code, its terminal, the IDE).
      if ((k === "working" || k === "attention") && root.a.agent) {
        root.island.agentService.focusAgent(root.a.agent)
        return
      }
      // A meeting about to start: straight into it.
      var ev = root.a.event
      if (k === "event" && ev && /^https:\/\//.test(ev.link || "") && ev.start - Date.now() < 5 * 60000) {
        Quickshell.execDetached(["xdg-open", ev.link])
        return
      }
      root.island.expand(k === "music" || k === "headset" ? "media" : k === "timer" ? "timer"
        : k === "event" ? "calendar" : k === "prayer" ? "prayer" : "ai")
    }
  }
}
