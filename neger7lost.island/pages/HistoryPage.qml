import QtQuick
import qs.Commons
import "../components"

Column {
  id: root
  property var island
  property string filter: "all"
  readonly property var entries: root.island.history.filter(function(item) {
    if (root.filter === "ai") return item.page === "ai"
    if (root.filter === "servers") return item.page === "servers"
    if (root.filter === "other") return item.page !== "ai" && item.page !== "servers"
    return true
  })
  spacing: Style.space(6)
  Flow {
    width: root.width
    spacing: Style.space(6)
    Chip {
      visible: !!root.island.alertData && !root.island.sharing
      text: root.island.tr("history.review").arg(root.island.pending.length + 1)
      tint: root.island.warn
      onClicked: { root.island.collapse(); root.island.alertOpen = true }
    }
    Repeater {
      model: ["all", "ai", "servers", "other"]
      Chip {
        text: root.island.tr("history.filter." + modelData)
        primary: root.filter === modelData
        tint: root.filter === modelData ? root.island.accent : root.island.textColor
        onClicked: root.filter = modelData
      }
    }
    Chip {
      visible: root.island.history.length > 0
      text: root.island.tr("history.clear")
      onClicked: root.island.clearHistory()
    }
  }
  PlainText {
    visible: !root.entries.length
    text: root.island.tr("history.empty")
    color: root.island.subtle
  }
  Repeater {
    model: root.entries
    Rectangle {
      width: root.width
      height: Style.space(38)
      radius: Style.space(12)
      color: hover.containsMouse ? Qt.rgba(1,1,1,0.14) : root.island.faint
      PlainText {
        id: time
        anchors { left: parent.left; leftMargin: Style.space(12); verticalCenter: parent.verticalCenter }
        text: new Date(modelData.at).toLocaleTimeString(root.island.locale, "HH:mm")
        color: modelData.color
        font.pixelSize: Style.font.caption
      }
      PlainText {
        anchors { left: time.right; leftMargin: Style.space(12); right: parent.right; rightMargin: Style.space(12); verticalCenter: parent.verticalCenter }
        text: modelData.title
      }
      MouseArea {
        id: hover
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.island.expand(modelData.page)
      }
    }
  }
}
