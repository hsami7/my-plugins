import QtQuick
import Quickshell
import qs.Commons
import "../components"

Column {
  id: root
  property var island
  property string openGroup: "appearance"
  property bool confirmReset: false
  spacing: Style.space(7)
  readonly property var disabled: island.disabledKinds
  Timer { id: resetTimer; interval: 3500; onTriggered: root.confirmReset = false }
  function cycle(key, options, current) {
    island.setOption(key, options[(options.indexOf(current) + 1) % options.length])
  }
  function move(key, list, index, delta) {
    var next = list.slice()
    next.splice(index + delta, 0, next.splice(index, 1)[0])
    if (key === "tabOrder") island.layoutOption(key,next)
    else island.setOption(key, next)
  }
  PlainText {
    width: parent.width
    font.bold: true
    text: root.island.tr("settings.display").arg(root.island.displayId || root.island.tr("settings.auto"))
  }
  PlainText { visible: root.island.saveFailed; text: root.island.tr("settings.failed"); color: root.island.bad }
  Chip {
    width: root.width
    text: (root.openGroup === "appearance" ? "▾ " : "▸ ") + root.island.tr("settings.groupAppearance")
    tint: root.openGroup === "appearance" ? root.island.accent : root.island.textColor
    onClicked: root.openGroup = root.openGroup === "appearance" ? "" : "appearance"
  }
  Column {
    visible: root.openGroup === "appearance"
    width: root.width
    spacing: Style.space(7)
    Repeater {
      model: [
        ["compactWidth",210,120,420,10], ["compactHeight",0,0,60,2], ["radius",24,4,40,2],
        ["motion",1,0,2,0.1], ["bounce",0.65,0,1.6,0.05], ["volume",0.8,0,1.5,0.05]
      ]
      Row {
        spacing: Style.space(6)
        readonly property string key: modelData[0]
        readonly property real value: key === "compactWidth" && root.island.layout.compactWidth ? root.island.layout.compactWidth : root.island.opt(key, modelData[1])
        function step(sign) {
          var v = Math.round((value + sign * modelData[4]) * 100) / 100
          if (key === "compactHeight" && v < 22) v = sign > 0 ? 22 : 0
          v = Math.min(modelData[3], Math.max(modelData[2], v))
          if (key === "compactWidth") root.island.layoutOption(key,v)
          else root.island.setOption(key,v)
        }
        PlainText { width: root.width - Style.space(174); anchors.verticalCenter: parent.verticalCenter; text: root.island.tr("settings." + parent.key) }
        Chip { text: "−"; onClicked: parent.step(-1) }
        PlainText {
          width: Style.space(76)
          anchors.verticalCenter: parent.verticalCenter
          horizontalAlignment: Text.AlignHCenter
          text: parent.key === "compactHeight" && !parent.value ? root.island.tr("settings.auto") : parent.value.toLocaleString(root.island.locale, 'f', modelData[4] < 1 ? 2 : 0)
        }
        Chip { text: "+"; onClicked: parent.step(1) }
      }
    }
  }
  Chip {
    width: root.width
    text: (root.openGroup === "behavior" ? "▾ " : "▸ ") + root.island.tr("settings.groupBehavior")
    tint: root.openGroup === "behavior" ? root.island.accent : root.island.textColor
    onClicked: root.openGroup = root.openGroup === "behavior" ? "" : "behavior"
  }
  Column {
    visible: root.openGroup === "behavior"
    width: root.width
    spacing: Style.space(7)
    Repeater {
      model: ["tone","screen","minimal","hover","remember","sound","quietFullscreen","hideShared","dedupe","focusQuiet","clipboard"]
      Row {
        readonly property var value: modelData === "minimal" ? root.island.minimal : root.island.opt(modelData, modelData === "tone" ? "auto" : modelData === "screen" ? "" : modelData !== "clipboard")
        PlainText { width: root.width - Style.space(168); text: root.island.tr("settings." + modelData); anchors.verticalCenter: parent.verticalCenter }
        Chip {
          text: modelData === "screen" ? parent.value || root.island.tr("settings.auto")
            : root.island.tr("settings." + (modelData === "tone" ? parent.value : parent.value ? "on" : "off"))
          onClicked: {
            if (modelData === "screen") root.cycle(modelData, [""].concat(Quickshell.screens.map(function(s) { return s.name })), parent.value)
            else if (modelData === "tone") root.cycle(modelData, ["auto","done","attention","server"], parent.value)
            else if (modelData === "minimal") root.island.layoutOption(modelData,!parent.value)
            else root.island.setOption(modelData, !parent.value)
          }
        }
      }
    }
  }
  Chip {
    width: root.width
    text: (root.openGroup === "layout" ? "▾ " : "▸ ") + root.island.tr("settings.groupLayout")
    tint: root.openGroup === "layout" ? root.island.accent : root.island.textColor
    onClicked: root.openGroup = root.openGroup === "layout" ? "" : "layout"
  }
  Column {
    visible: root.openGroup === "layout"
    width: root.width
    spacing: Style.space(7)
    Repeater {
      model: ["priority","tabOrder"]
      Column {
        id: section
        width: root.width
        spacing: Style.space(5)
        readonly property string key: modelData
        readonly property var list: key === "priority" ? root.island.activityOrder : root.island.tabOrder
        PlainText { text: root.island.tr("settings." + section.key); font.bold: true; color: root.island.accent }
        Repeater {
          model: section.list
          Row {
            spacing: Style.space(6)
            PlainText {
              width: root.width - Style.space(178)
              text: root.island.tr((section.key === "priority" ? "activity." : "tab.") + modelData)
              anchors.verticalCenter: parent.verticalCenter
            }
            Chip { text: "↑"; enabledState: index > 0; onClicked: root.move(section.key, section.list, index, -1) }
            Chip { text: "↓"; enabledState: index + 1 < section.list.length; onClicked: root.move(section.key, section.list, index, 1) }
            Chip {
              visible: section.key === "priority"
              readonly property bool off: root.disabled.indexOf(modelData) >= 0
              text: root.island.tr(off ? "settings.off" : "settings.on")
              onClicked: root.island.setOption("disabled", off ? root.disabled.filter(function(k) { return k !== modelData }) : root.disabled.concat([modelData]))
            }
          }
        }
      }
    }
  }
  Chip {
    text: root.island.tr(root.confirmReset ? "settings.resetConfirm" : "settings.reset")
    tint: root.island.bad
    onClicked: {
      if (!root.confirmReset) { root.confirmReset = true; resetTimer.restart(); return }
      root.confirmReset = false
      root.island.resetOptions()
    }
  }
}
