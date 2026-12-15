import QtQuick
import qs.Commons
import "../components"

// Timer: a countdown with presets, +1 min, pause and stop; or a stopwatch.
// It keeps running while the island is closed (the island or a bubble shows it).
Item {
  id: root
  property var island
  readonly property var t: island.timerService

  implicitHeight: Style.space(160)

  Ring {
    id: dial
    anchors.left: parent.left
    anchors.leftMargin: Style.space(6)
    anchors.verticalCenter: parent.verticalCenter
    size: Style.space(104)
    thickness: Style.space(6)
    value: root.t.kind === "timer" ? root.t.progress : root.t.kind === "stopwatch" ? (root.t.elapsedMs % 60000) / 60000 : 0
    animated: root.t.kind !== "stopwatch"
    color: root.t.running ? root.island.accent : root.island.subtle
    label: ""
  }
  Column {
    anchors.centerIn: dial
    spacing: Style.space(2)
    PlainText {
      anchors.horizontalCenter: parent.horizontalCenter
      text: root.t.active ? root.t.label : "0:00"
      font.pixelSize: Style.font.display
      font.bold: true
      font.features: { "tnum": 1 }
      color: root.t.active ? root.island.textColor : root.island.subtle
    }
    PlainText {
      anchors.horizontalCenter: parent.horizontalCenter
      text: root.t.kind === "stopwatch" ? root.island.tr("timer.stopwatch")
        : root.t.kind === "timer" ? (root.t.running ? root.island.tr("timer.running") : root.island.tr("timer.paused"))
        : root.island.tr("timer.ready")
      color: root.island.subtle
      font.pixelSize: Style.font.caption
    }
  }

  Column {
    anchors.left: dial.right
    anchors.leftMargin: Style.space(18)
    anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter
    spacing: Style.space(10)

    Chip {
      visible: !root.t.active
      text: root.island.tr("timer.pomodoro")
      glyph: "\u{F051F}"
      onClicked: root.t.pomodoro()
    }
    PlainText {
      visible: !!root.t.phase
      text: root.t.phase ? root.island.tr("timer." + root.t.phase).arg(root.t.rounds) : ""
      color: root.island.accent
    }
    // Presets (start a countdown right away)
    Flow {
      visible: !root.t.active
      width: parent.width
      spacing: Style.space(6)
      Repeater {
        model: [1, 5, 10, 25, 45]
        Chip {
          text: root.island.tr("timer.minutes").arg(modelData)
          tint: root.island.textColor
          onClicked: root.t.startTimer(modelData * 60)
        }
      }
    }

    Row {
      spacing: Style.space(6)
      Chip {
        visible: root.t.active
        primary: true
        tint: root.island.accent
        glyph: root.t.running ? "\u{F03E4}" : "\u{F040A}"
        text: root.t.running ? root.island.tr("timer.pause") : root.island.tr("timer.resume")
        onClicked: root.t.toggle()
      }
      Chip {
        visible: root.t.kind === "timer"
        glyph: "\u{F0415}"
        tint: root.island.textColor
        text: root.island.tr("timer.addMinute")
        onClicked: root.t.addMinute()
      }
      Chip {
        visible: root.t.kind !== "timer"
        glyph: "\u{F006B}"
        tint: root.island.textColor
        text: root.island.tr("timer.stopwatch")
        enabledState: root.t.kind !== "stopwatch"
        onClicked: root.t.startStopwatch()
      }
      Chip {
        visible: root.t.active
        glyph: "\u{F04DB}"
        tint: root.island.bad
        onClicked: root.t.stop()
      }
    }
  }
}
