import QtQuick
import qs.Commons
import "../components"
import "../IslandModel.js" as Model

// Weather: today where you are (Open-Meteo), and your world clocks.
Item {
  id: root
  property var island
  readonly property var today: island.todayService
  readonly property var w: today.weather
  readonly property var info: w ? Model.weatherInfo(w.code, w.day) : null

  implicitHeight: col.implicitHeight

  Column {
    id: col
    width: parent.width
    spacing: Style.space(10)

    PlainText {
      visible: !root.w
      text: root.island.tr(root.today.weatherOn ? "weather.loading" : "weather.off")
      color: root.island.subtle
    }

    // Now
    Item {
      visible: !!root.w
      width: parent.width
      height: Style.space(84)

      Row {
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(14)
        PlainText {
          anchors.verticalCenter: parent.verticalCenter
          text: root.info ? root.info.glyph : ""
          font.pixelSize: Style.font.displayLarge + Style.space(22)
          color: root.w && root.w.day ? "#fcd34d" : "#c4b5fd"
        }
        Column {
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(2)
          PlainText {
            text: root.w ? root.w.temp + "°" : ""
            font.pixelSize: Style.font.displayLarge + Style.space(4)
            font.bold: true
          }
          PlainText {
            text: root.info ? root.info.text : ""
            font.bold: true
            font.pixelSize: Style.font.bodySmall
          }
          PlainText {
            text: (root.today.info.weatherCity || "") + (root.w ? "  ·  " + root.island.tr("weather.hl").arg(root.w.max).arg(root.w.min) : "")
            color: root.island.subtle
            font.pixelSize: Style.font.caption
          }
        }
      }

      Grid {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        columns: 2
        columnSpacing: Style.space(6)
        rowSpacing: Style.space(6)
        Repeater {
          model: root.w ? [
            { k: root.island.tr("weather.feels"), v: root.w.feels + "°" },
            { k: root.island.tr("weather.humidity"), v: root.w.humidity + "%" },
            { k: root.island.tr("weather.wind"), v: root.w.wind + " km/h" },
            { k: root.island.tr("weather.rain"), v: root.w.rain + "%" }
          ] : []
          Rectangle {
            width: Style.space(96)
            height: Style.space(36)
            radius: Style.space(10)
            color: Qt.rgba(1, 1, 1, 0.05)
            Column {
              anchors.centerIn: parent
              spacing: 0
              PlainText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: modelData.v
                font.bold: true
                font.pixelSize: Style.font.bodySmall
              }
              PlainText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: modelData.k
                color: root.island.subtle
                font.pixelSize: Style.font.caption - 1
              }
            }
          }
        }
      }
    }

    // World clocks
    PlainText {
      visible: root.today.clocks.length > 0
      text: root.island.tr("weather.world")
      color: root.island.subtle
      font.pixelSize: Style.font.caption
    }
    Flow {
      width: parent.width
      spacing: Style.space(8)
      Repeater {
        model: root.today.clocks
        Rectangle {
          readonly property bool day: modelData.hours >= 7 && modelData.hours < 20
          width: (col.width - Style.space(8)) / 2
          height: Style.space(42)
          radius: Style.space(12)
          color: Qt.rgba(1, 1, 1, 0.05)
          PlainText {
            x: Style.space(12)
            anchors.verticalCenter: parent.verticalCenter
            text: parent.day ? "\u{F0599}" : "\u{F0594}"
            color: parent.day ? "#fcd34d" : "#c4b5fd"
            font.pixelSize: Style.font.subtitle
          }
          Column {
            anchors.left: parent.left
            anchors.leftMargin: Style.space(38)
            anchors.verticalCenter: parent.verticalCenter
            spacing: 0
            PlainText {
              text: modelData.name
              font.bold: true
              font.pixelSize: Style.font.bodySmall
            }
            PlainText {
              readonly property int d: modelData.diff
              text: d === 0 ? root.island.tr("weather.sameTime")
                : (d > 0 ? "+" : "−") + Math.floor(Math.abs(d) / 60) + (Math.abs(d) % 60 ? ":" + (Math.abs(d) % 60) : "") + "h"
              color: root.island.subtle
              font.pixelSize: Style.font.caption
            }
          }
          PlainText {
            anchors.right: parent.right
            anchors.rightMargin: Style.space(12)
            anchors.verticalCenter: parent.verticalCenter
            text: modelData.text
            font.bold: true
            font.pixelSize: Style.font.subtitle
            font.features: { "tnum": 1 }
            color: parent.day ? root.island.textColor : root.island.subtle
          }
        }
      }
    }
  }
}
