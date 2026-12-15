import QtQuick
import qs.Commons
import "../components"

Column {
  id: root
  property var island
  property var items: []
  property var allItems: []
  spacing: Style.space(8)

  readonly property string query: searchField.text.trim().toLowerCase()
  readonly property var filtered: {
    var source = query ? (allItems.length ? allItems : items) : items
    if (!query) return source
    return source.filter(function(item) {
      return item && (item.label.toLowerCase().indexOf(root.query) >= 0 || item.id.toLowerCase().indexOf(root.query) >= 0)
    })
  }

  Rectangle {
    width: root.width
    height: Style.space(34)
    radius: Style.space(12)
    color: "#151517"
    border.width: 1
    border.color: searchField.activeFocus ? root.island.accent : Qt.rgba(1, 1, 1, 0.06)
    PlainText {
      id: searchIcon
      x: Style.space(12)
      anchors.verticalCenter: parent.verticalCenter
      text: "\u{F0349}"
      color: root.island.subtle
      font.pixelSize: Style.font.bodySmall
    }
    TextInput {
      id: searchField
      anchors { left: searchIcon.right; leftMargin: Style.space(8); right: parent.right; rightMargin: Style.space(12); verticalCenter: parent.verticalCenter }
      color: root.island.textColor
      selectionColor: root.island.accent
      font.pixelSize: Style.font.bodySmall
      clip: true
      maximumLength: 40
      onActiveFocusChanged: root.island.typing = activeFocus
      Keys.onReturnPressed: if (root.filtered.length > 0) root.island.page = root.filtered[0].id
      Component.onCompleted: Qt.callLater(function() { if (root.visible) forceActiveFocus() })
      PlainText {
        anchors.fill: parent
        visible: searchField.text === "" && !searchField.activeFocus
        text: root.island.tr("more.search")
        color: root.island.subtle
        font.pixelSize: Style.font.bodySmall
      }
    }
  }

  Flow {
    width: root.width
    spacing: Style.space(6)
    Repeater {
      model: root.filtered
      Rectangle {
        width: index === root.filtered.length - 1 && index % 2 === 0 ? root.width : (root.width-root.spacing)/2
        height: Style.space(42)
        radius: Style.space(12)
        color: mouse.containsMouse ? "#28282c" : "#151517"
        PlainText {
          x: Style.space(14)
          anchors.verticalCenter: parent.verticalCenter
          text: modelData.glyph
          color: root.island.accent
          font.pixelSize: Style.font.subtitle
        }
        PlainText {
          x: Style.space(48)
          anchors.verticalCenter: parent.verticalCenter
          text: modelData.label
        }
        MouseArea {
          id: mouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: root.island.page = modelData.id
        }
      }
    }
  }
}
