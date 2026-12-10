import QtQuick
import qs.Commons
import "../components"

// Plugins: installed Omarchy plugins, with one-click Open for panels/overlays
// (like Omagen, Voxtype, Lock Screen Explorer) and bar widgets, plus Enable/Disable.
Item {
  id: root
  property var island

  readonly property var svc: island.pluginService
  property string filter: "mine"   // mine | builtin | all

  readonly property var visiblePlugins: {
    var list = svc.plugins || []
    var out = []
    for (var i = 0; i < list.length; i++) {
      var p = list[i]
      if (filter === "mine" && p.firstParty) continue
      if (filter === "builtin" && (!p.firstParty || !p.hasOverlay)) continue
      out.push(p)
    }
    return out
  }

  implicitHeight: col.implicitHeight

  Column {
    id: col
    width: parent.width
    spacing: Style.space(8)

    // Filter pills
    Row {
      width: parent.width
      spacing: Style.space(6)
      Repeater {
        model: [
          { id: "mine", label: root.island.tr("plugins.mine") },
          { id: "builtin", label: root.island.tr("plugins.builtin") },
          { id: "all", label: root.island.tr("plugins.all") }
        ]
        Chip {
          primary: root.filter === modelData.id
          tint: root.island.accent
          text: modelData.label
          onClicked: root.filter = modelData.id
        }
      }
      Item { width: Math.max(0, parent.width - Style.space(260)); height: 1 }
    }

    PlainText {
      visible: root.visiblePlugins.length === 0
      width: parent.width
      horizontalAlignment: Text.AlignHCenter
      color: root.island.subtle
      font.pixelSize: Style.font.bodySmall
      topPadding: Style.space(12)
      bottomPadding: Style.space(12)
      text: root.svc.loading ? root.island.tr("plugins.loading") : root.island.tr("plugins.empty")
    }

    Flickable {
      visible: root.visiblePlugins.length > 0
      width: parent.width
      height: Math.min(listCol.implicitHeight, Style.space(286))
      contentWidth: width
      contentHeight: listCol.implicitHeight
      clip: true
      boundsBehavior: Flickable.StopAtBounds

      Column {
        id: listCol
        width: parent.width
        spacing: Style.space(6)

        Repeater {
          model: root.visiblePlugins
          Rectangle {
            id: card
            readonly property var p: modelData
            width: listCol.width
            height: Style.space(52)
            radius: Style.space(14)
            color: cardMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(1, 1, 1, 0.055)
            border.width: 1
            border.color: p.enabled ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(1, 1, 1, 0.03)
            opacity: p.enabled ? 1 : 0.65
            Behavior on color { ColorAnimation { duration: Style.duration(120) } }

            MouseArea {
              id: cardMouse
              anchors.fill: parent
              hoverEnabled: true
              acceptedButtons: Qt.NoButton
            }

            Column {
              anchors.left: parent.left
              anchors.leftMargin: Style.space(12)
              anchors.right: actionsRow.left
              anchors.rightMargin: Style.space(8)
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(2)
              PlainText {
                width: parent.width
                text: card.p.name
                font.bold: true
                font.pixelSize: Style.font.bodySmall
              }
              PlainText {
                width: parent.width
                color: root.island.subtle
                font.pixelSize: Style.font.caption
                text: card.p.kindLabel + (card.p.enabled ? "" : "  ·  " + root.island.tr("plugins.disabled"))
              }
            }

            Row {
              id: actionsRow
              anchors.right: parent.right
              anchors.rightMargin: Style.space(8)
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(6)

              Chip {
                visible: card.p.openable
                primary: card.p.hasOverlay
                tint: root.island.accent
                glyph: "\u{F03CC}"
                text: root.island.tr("plugins.open")
                pad: Style.space(9)
                onClicked: {
                  root.island.collapse()
                  root.svc.openPlugin(card.p.id)
                }
              }

              Chip {
                visible: card.p.canDisable
                tint: card.p.enabled ? root.island.subtle : root.island.good
                text: root.svc.busyId === card.p.id ? "…" : (card.p.enabled ? root.island.tr("plugins.disable") : root.island.tr("plugins.enable"))
                pad: Style.space(8)
                onClicked: root.svc.toggleEnabled(card.p.id, card.p.enabled)
              }
            }
          }
        }
      }
    }
  }
}
