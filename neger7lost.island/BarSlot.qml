import QtQuick
import Quickshell
import qs.Commons
import qs.Ui
import "IslandModel.js" as Model

// Holds a gap in the bar exactly as wide as the closed island, so the island
// sits over it and the widgets around it are never covered.
BarWidget {
  id: root
  moduleName: "neger7lost.island"

  WatchedFile { id: configFile; path: Quickshell.env("HOME") + "/.config/omarchy/neger7lost-island.json" }
  readonly property var cfg: Model.parseJson(configFile.text) || ({})
  // the island, plus room for a bubble on each side
  readonly property string displayId: Screen.name
  readonly property var layout: cfg.layouts && cfg.layouts[displayId] || {}
  readonly property int span: Style.space(Model.num(layout.compactWidth || cfg.compactWidth, 120, 420, 210)) + 2 * (Math.max(barSize, Model.num(cfg.compactHeight, 0, 80, 0)) + Style.space(10))

  implicitWidth: vertical ? barSize : span
  implicitHeight: vertical ? span : barSize
}
