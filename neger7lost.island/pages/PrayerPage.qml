import QtQuick
import qs.Commons
import "../components"
import "../IslandModel.js" as Model

// Prayer: the next prayer with its countdown, today's timetable (the current
// one highlighted), the city and the Hijri date. Times come from Aladhan for
// your location (~/.config/omarchy/prayer-location.json).
Item {
  id: root
  property var island
  readonly property var today: island.todayService
  readonly property var p: today.prayer
  readonly property var s: today.schedule
  readonly property var nextP: today.nextPrayer
  readonly property real now: island.clock.getTime()

  implicitHeight: Style.space(p && p.ok ? 214 : 56)

  function until(ms) {
    var m = Math.max(0, Math.round((ms - now) / 60000))
    var h = Math.floor(m / 60)
    m = m % 60
    return h > 0 ? root.island.tr("prayer.hm").arg(h).arg(m) : root.island.tr("prayer.m").arg(m)
  }

  PlainText {
    visible: !root.p || !root.p.ok
    anchors.centerIn: parent
    text: root.island.tr(root.today.prayerOn ? "prayer.loading" : "prayer.off")
    color: root.island.subtle
  }

  Item {
    visible: !!root.p && root.p.ok
    anchors.fill: parent

    // Next prayer
    Column {
      id: left
      width: Style.space(150)
      anchors.verticalCenter: parent.verticalCenter
      spacing: Style.space(6)

      Item {
        anchors.horizontalCenter: parent.horizontalCenter
        width: Style.space(118); height: width
        Ring {
          anchors.fill: parent
          size: parent.width
          thickness: Style.space(6)
          // Fills up over the time since the previous prayer.
          value: {
            if (!root.nextP || !root.s) return 0
            var prev = root.s.current ? root.s.current.at : root.nextP.at - 6 * 3600000
            return Math.max(0, Math.min(1, (root.now - prev) / Math.max(1, root.nextP.at - prev)))
          }
          color: root.island.prayerColor
          label: ""
          animated: false
        }
        Column {
          anchors.centerIn: parent
          spacing: Style.space(1)
          PlainText {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "\u{F1827}"
            color: root.island.prayerColor
            font.pixelSize: Style.font.heading
          }
          PlainText {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.nextP ? root.nextP.name : ""
            font.bold: true
            font.pixelSize: Style.font.title
          }
          PlainText {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.nextP ? root.until(root.nextP.at) : ""
            color: root.island.subtle
            font.pixelSize: Style.font.caption
          }
        }
      }
      PlainText {
        anchors.horizontalCenter: parent.horizontalCenter
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        text: root.p ? root.p.city + (root.p.country ? ", " + root.p.country : "") : ""
        font.pixelSize: Style.font.bodySmall
        font.bold: true
      }
      PlainText {
        anchors.horizontalCenter: parent.horizontalCenter
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        text: root.p ? root.p.hijri : ""
        color: root.island.subtle
        font.pixelSize: Style.font.caption
        wrapMode: Text.WordWrap
        maximumLineCount: 2
      }
    }

    // Timetable
    Column {
      anchors.left: left.right
      anchors.leftMargin: Style.space(14)
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      spacing: Style.space(4)
      Repeater {
        model: root.s ? root.s.list : []
        Rectangle {
          readonly property bool isNext: !!root.nextP && root.nextP.name === modelData.name
          readonly property bool isNow: !!root.s.current && root.s.current.name === modelData.name
          readonly property bool past: modelData.at < root.now && !isNow
          width: parent.width
          height: Style.space(30)
          radius: Style.space(10)
          // The one coming up is what the ring counts down to: it's the lit row.
          color: isNext ? Qt.rgba(0.37, 0.92, 0.83, 0.16) : Qt.rgba(1, 1, 1, 0.06)
          border.width: isNext ? 1 : 0
          border.color: root.island.prayerColor
          opacity: past && !isNext ? 0.55 : 1
          PlainText {
            x: Style.space(12)
            anchors.verticalCenter: parent.verticalCenter
            text: modelData.name
            font.bold: parent.isNow || parent.isNext
            font.pixelSize: Style.font.bodySmall
            color: modelData.sunrise ? root.island.subtle : root.island.textColor
          }
          PlainText {
            anchors.right: timeText.left
            anchors.rightMargin: Style.space(10)
            anchors.verticalCenter: parent.verticalCenter
            visible: parent.isNext
            text: root.nextP && root.nextP.tomorrow ? root.island.tr("prayer.tomorrow") + " · " + root.until(root.nextP.at) : root.until(modelData.at)
            color: root.island.prayerColor
            font.pixelSize: Style.font.caption
          }
          PlainText {
            id: timeText
            anchors.right: parent.right
            anchors.rightMargin: Style.space(12)
            anchors.verticalCenter: parent.verticalCenter
            text: modelData.time
            font.bold: true
            font.features: { "tnum": 1 }
            font.pixelSize: Style.font.bodySmall
          }
        }
      }
    }
  }
}
