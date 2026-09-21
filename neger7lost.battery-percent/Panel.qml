import QtQuick
import Quickshell.Services.UPower
import Quickshell.Io
import qs.Commons
import qs.Ui

Panel {
  id: root
  moduleName: "neger7lost.battery-percent"
  ipcTarget: "neger7lost.battery-percent"
  manageIpc: false

  readonly property color foreground: bar ? bar.barForeground : Color.foreground
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family

  readonly property var device: UPower.displayDevice
  readonly property bool charging: device && device.state === UPowerDeviceState.Charging
  readonly property int percent: device ? Math.round(device.percentage * 100) : 0

  property color themeGreen: "#2ec27e"

  FileView {
    id: colorsFile
    path: Color.currentThemePath + "/colors.toml"
    watchChanges: true
    printErrors: false
    onLoaded: {
      var lines = text().split("\n")
      for (var i = 0; i < lines.length; i++) {
        var match = lines[i].match(/^\s*green\s*=\s*["']?(#[0-9A-Fa-f]{6})/)
        if (match) {
          themeGreen = match[1]
          break
        }
      }
    }
  }

  visible: device !== null
  implicitWidth: visible ? button.implicitWidth : 0
  implicitHeight: visible ? button.implicitHeight : 0

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.percent + "%"
    foreground: root.charging ? root.themeGreen : root.foreground
    fontFamily: root.fontFamily
    fontSize: Style.font.bodySmall
    horizontalMargin: 2
  }
}
