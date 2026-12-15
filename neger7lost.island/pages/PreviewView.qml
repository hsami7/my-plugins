import QtQuick
import Quickshell
import qs.Commons
import "../components"
import "../IslandModel.js" as Model

Item {
  id: root
  property var island
  readonly property var p: island.primary.kind === "music" ? island.player : null
  readonly property var ev: island.primary.kind === "event" ? island.primary.event : null
  readonly property bool timer: island.primary.kind === "timer"
  readonly property var agent: island.agentService.attentionAgent || island.agentService.workingAgents[0] || null
  readonly property bool join: !!ev && /^https:\/\//.test(ev.link || "")
  Artwork {
    id: cover
    x: Style.space(14); width: Style.space(48); height: width; radius: Style.space(11)
    anchors.verticalCenter: parent.verticalCenter
    color: "#242428"
    Image { id: image; anchors.fill: parent; source: root.visible && root.p ? root.p.trackArtUrl || "" : ""; asynchronous: true; sourceSize.width: 96; fillMode: Image.PreserveAspectCrop }
    PlainText {
      anchors.centerIn: parent
      visible: image.status !== Image.Ready
      text: root.p ? "\u{F075A}" : root.ev ? "\u{F00ED}" : root.timer ? "\u{F051F}" : root.agent ? "\u{F06A9}" : "\u{F0256}"
      font.pixelSize: Style.font.heading
    }
  }
  Column {
    anchors { left: cover.right; leftMargin: Style.space(12); right: action.left; rightMargin: Style.space(8); verticalCenter: parent.verticalCenter }
    spacing: Style.space(3)
    PlainText {
      width: parent.width; font.bold: true
      text: root.p ? root.p.trackTitle || root.p.identity : root.ev ? root.ev.title : root.timer ? root.island.timerService.label : root.agent ? root.agent.name : root.island.tr("preview.idle")
    }
    PlainText {
      width: parent.width; color: root.island.subtle; font.pixelSize: Style.font.bodySmall
      text: root.p ? root.p.trackArtist || root.p.identity : root.ev ? Qt.formatTime(new Date(root.ev.start),"HH:mm") : root.timer ? root.island.tr("tab.timer") : root.agent ? root.agent.state === "attention" ? root.island.tr("compact.needsYou") : root.island.tr("preview.agent") : root.island.tr("preview.ready")
    }
  }
  Chip {
    id: action
    anchors { right: parent.right; rightMargin: Style.space(12); verticalCenter: parent.verticalCenter }
    glyph: root.p || root.timer ? (root.p ? root.p.isPlaying : root.island.timerService.running) ? "\u{F03E4}" : "\u{F040A}" : ""
    text: root.p || root.timer ? "" : root.island.tr(root.join ? "preview.join" : "preview.open")
    enabledState: !root.p || root.p.canTogglePlaying
    onClicked: {
      if (root.p) root.p.togglePlaying()
      else if (root.timer) root.island.timerService.toggle()
      else if (root.join) { root.island.collapse(); Quickshell.execDetached(["xdg-open",root.ev.link]) }
      else if (root.island.alertData && !root.island.sharing) root.island.alertOpen = true
      else root.island.expand(root.ev ? "calendar" : root.agent ? "ai" : "")
    }
  }
}
