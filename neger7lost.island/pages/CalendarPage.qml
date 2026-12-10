import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import "../components"
import "../IslandModel.js" as Model

// Calendar: the month on the left (a dot per calendar with events that day),
// the chosen day's agenda on the right, with Join for Meet / Teams / Zoom.
// Not connected yet: links to where Google and Microsoft give you your
// private calendar address, and a field to paste it.
Item {
  id: root
  property var island
  readonly property var cal: island.calendarService
  readonly property var loc: island.locale

  property date shown: new Date()                         // month on screen
  property real selected: dayStart(new Date().getTime())   // chosen day
  property bool adding: false
  property bool eventForm: false
  property string eventError: ""

  // Save the event typed in the form: its start is the time on the selected day.
  function saveEvent() {
    var t = evTime.text.trim().match(/^(\d{1,2}):(\d{2})$/)
    if (!t || Number(t[1]) > 23 || Number(t[2]) > 59) { eventError = island.tr("cal.evBadTime"); return }
    var len = Math.round(Number(evLength.text.trim() || "60"))
    if (!(len > 0 && len <= 1440)) { eventError = island.tr("cal.evBadLength"); return }
    var start = dayStart(selected) + Number(t[1]) * 3600000 + Number(t[2]) * 60000
    eventError = ""
    eventProc.command = [island.pluginDir + "/bin/island-calendar", "event-add", String(start), String(len), evTitle.text.trim(), evLocation.text.trim()]
    eventProc.running = true
  }

  Process {
    id: eventProc
    stdout: StdioCollector {
      onStreamFinished: {
        var d = Model.parseJson(this.text)
        if (d && d.ok) { root.eventForm = false; root.island.typing = false; root.cal.refresh(false) }
      }
    }
    stderr: StdioCollector {
      onStreamFinished: if (this.text.trim()) root.eventError = Model.clean(this.text.replace(/^island-calendar: /, ""), 120)
    }
  }
  Process {
    id: removeProc
    onExited: root.cal.refresh(false)
  }
  property string hint: ""          // where to find the link, after a provider button
  property string confirmRemove: "" // calendar chip clicked once, waiting for a second click
  Timer {
    id: confirmTimer
    interval: 4000
    onTriggered: root.confirmRemove = ""
  }
  readonly property bool connectView: !cal.connected || adding

  implicitHeight: connectView ? connectCol.implicitHeight : Style.space(260)

  function dayStart(ms) { var d = new Date(ms); return new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime() }
  function sameDay(a, b) { return dayStart(a) === dayStart(b) }
  function fmtTime(ms) { return new Date(ms).toLocaleTimeString(loc, loc.timeFormat(Locale.ShortFormat)) }

  readonly property int firstDay: { var f = loc.firstDayOfWeek; return f === 0 ? 0 : f % 7 }   // 0 Sunday .. 6 Saturday
  readonly property var cells: {
    var first = new Date(shown.getFullYear(), shown.getMonth(), 1)
    var lead = (first.getDay() - firstDay + 7) % 7
    var out = []
    for (var i = 0; i < 42; i++) {
      var d = new Date(shown.getFullYear(), shown.getMonth(), 1 - lead + i)
      out.push(d.getTime())
    }
    return out
  }
  // day start -> up to three colors of calendars with events that day
  readonly property var dots: {
    var map = {}
    var evs = cal.events
    var from = cells[0], to = cells[41] + 86400000
    for (var i = 0; i < evs.length; i++) {
      var e = evs[i]
      if (e.end <= from || e.start >= to) continue
      for (var t = dayStart(Math.max(e.start, from)); t < Math.min(e.end, to); t += 86400000) {
        var k = String(dayStart(t))
        var list = map[k] || (map[k] = [])
        if (list.indexOf(e.color) < 0 && list.length < 3) list.push(e.color)
        if (e.end - e.start <= 0) break
      }
    }
    return map
  }
  readonly property var agenda: Model.eventsOn(cal.events, selected)
  // Room for five events, less when a calendar's error is shown above them.
  readonly property int agendaRows: Math.max(3, 5 - Math.min(2, cal.problems.length))

  // ---------------------------------------------------------- connect

  Column {
    id: connectCol
    visible: root.connectView
    width: parent.width
    spacing: Style.space(10)

    PlainText {
      width: parent.width
      text: root.island.tr("cal.connectTitle")
      font.bold: true
      font.pixelSize: Style.font.subtitle
    }
    PlainText {
      width: parent.width
      text: root.island.tr("cal.connectExplain")
      color: root.island.subtle
      font.pixelSize: Style.font.bodySmall
      wrapMode: Text.WordWrap
      maximumLineCount: 5
    }
    Row {
      spacing: Style.space(8)
      Chip {
        glyph: "\u{F02AD}"
        tint: "#60a5fa"
        text: root.island.tr("cal.openGoogle")
        onClicked: {
          root.hint = root.island.tr("cal.googleHelp")
          Quickshell.execDetached(["xdg-open", "https://calendar.google.com/calendar/r/settings"])
        }
      }
      Chip {
        glyph: "\u{F0D22}"
        tint: "#38bdf8"
        text: root.island.tr("cal.openOutlook")
        onClicked: {
          root.hint = root.island.tr("cal.outlookHelp")
          Quickshell.execDetached(["xdg-open", "https://outlook.live.com/calendar/0/options/calendar/SharedCalendars"])
        }
      }
      Chip {
        glyph: "\u{F0D22}"
        tint: "#38bdf8"
        text: root.island.tr("cal.openWork")
        onClicked: {
          root.hint = root.island.tr("cal.outlookHelp")
          Quickshell.execDetached(["xdg-open", "https://outlook.office.com/calendar/options/calendar/SharedCalendars"])
        }
      }
    }
    PlainText {
      visible: root.hint !== ""
      width: parent.width
      text: root.hint
      color: root.island.textColor
      font.pixelSize: Style.font.caption
      wrapMode: Text.WordWrap
      maximumLineCount: 3
    }
    Rectangle {
      width: parent.width
      height: Style.space(34)
      radius: Style.space(10)
      color: Qt.rgba(1, 1, 1, 0.07)
      border.width: 1
      border.color: urlField.activeFocus ? root.island.accent : Qt.rgba(1, 1, 1, 0.1)
      TextInput {
        id: urlField
        anchors.fill: parent
        anchors.leftMargin: Style.space(12)
        anchors.rightMargin: Style.space(12)
        verticalAlignment: TextInput.AlignVCenter
        color: root.island.textColor
        selectionColor: root.island.accent
        font.family: "monospace"
        font.pixelSize: Style.font.bodySmall
        clip: true
        maximumLength: 2000
        echoMode: activeFocus ? TextInput.Normal : TextInput.Password
        onActiveFocusChanged: if (activeFocus) root.island.typing = true
        onAccepted: addButton.clicked(Qt.LeftButton)
        PlainText {
          anchors.verticalCenter: parent.verticalCenter
          visible: urlField.text === ""
          text: root.island.tr("cal.pastePlaceholder")
          color: Qt.rgba(1, 1, 1, 0.3)
          font.family: "monospace"
          font.pixelSize: Style.font.bodySmall
        }
      }
      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.IBeamCursor
        onPressed: function(m) { root.island.typing = true; urlField.forceActiveFocus(); m.accepted = false }
      }
    }
    PlainText {
      visible: root.cal.lastError !== ""
      width: parent.width
      text: root.cal.lastError
      color: root.island.bad
      font.pixelSize: Style.font.caption
      wrapMode: Text.WordWrap
      maximumLineCount: 2
    }
    // Connected calendars, removable (click, then click again to confirm).
    Flow {
      width: parent.width
      spacing: Style.space(6)
      visible: root.cal.info.calendars.length > 0
      Repeater {
        model: root.cal.info.calendars
        Chip {
          readonly property bool confirming: root.confirmRemove === modelData.name
          glyph: "\u{F0156}"
          tint: confirming ? root.island.bad : modelData.color
          primary: confirming
          text: confirming ? root.island.tr("cal.removeConfirm").arg(modelData.name)
            : modelData.name + (modelData.error ? "  ⚠" : "")
          onClicked: {
            if (confirming) {
              root.confirmRemove = ""
              confirmTimer.stop()
              root.cal.remove(modelData.name)
            } else {
              root.confirmRemove = modelData.name
              confirmTimer.restart()
            }
          }
        }
      }
    }
    // Why a calendar is marked ⚠.
    Repeater {
      model: root.cal.problems
      PlainText {
        width: parent.width
        text: "⚠ " + root.island.tr("cal.problem").arg(modelData.name).arg(modelData.error)
        color: root.island.bad
        font.pixelSize: Style.font.caption
        wrapMode: Text.WordWrap
        maximumLineCount: 2
      }
    }
    Row {
      width: parent.width
      layoutDirection: Qt.RightToLeft
      spacing: Style.space(8)
      Chip {
        id: addButton
        primary: true
        tint: root.island.accent
        glyph: "\u{F0415}"
        text: root.cal.busy ? root.island.tr("cal.adding") : root.island.tr("cal.add")
        enabledState: urlField.text.trim() !== "" && !root.cal.busy
        onClicked: root.cal.add(urlField.text.trim(), "")
      }
      Chip {
        visible: root.cal.connected
        tint: root.island.subtle
        glyph: "\u{F0156}"
        text: root.island.tr("vps.cancel")
        onClicked: { root.adding = false; root.hint = ""; root.island.typing = false }
      }
    }
    Connections {
      target: root.cal
      function onAdded(ok) {
        if (!ok) return
        urlField.text = ""
        root.hint = ""
        root.adding = false
        root.island.typing = false
      }
    }
  }

  // ---------------------------------------------------------- month + agenda

  Item {
    visible: !root.connectView
    anchors.fill: parent

    // Month
    Item {
      id: month
      width: Style.space(232)
      height: parent.height

      Item {
        id: head
        width: parent.width
        height: Style.space(26)
        PlainText {
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          text: root.shown.toLocaleDateString(root.loc, "MMMM yyyy")
          font.bold: true
          font.pixelSize: Style.font.subtitle
        }
        Row {
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(2)
          Repeater {
            model: [{ g: "\u{F0141}", d: -1 }, { g: "\u{F0142}", d: 1 }]
            PlainText {
              text: modelData.g
              color: navMouse.containsMouse ? root.island.textColor : root.island.subtle
              font.pixelSize: Style.font.heading
              MouseArea {
                id: navMouse
                anchors.fill: parent
                anchors.margins: -Style.space(4)
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.shown = new Date(root.shown.getFullYear(), root.shown.getMonth() + modelData.d, 1)
              }
            }
          }
        }
      }

      Row {
        id: weekdays
        y: head.height + Style.space(2)
        Repeater {
          model: 7
          PlainText {
            width: month.width / 7
            horizontalAlignment: Text.AlignHCenter
            text: root.loc.dayName((root.firstDay + index) % 7, Locale.NarrowFormat)
            color: root.island.subtle
            font.pixelSize: Style.font.caption
          }
        }
      }

      Grid {
        y: weekdays.y + weekdays.height + Style.space(4)
        columns: 7
        Repeater {
          model: root.cells
          Item {
            id: cell
            readonly property real t: modelData
            readonly property bool inMonth: new Date(t).getMonth() === root.shown.getMonth()
            readonly property bool isToday: root.sameDay(t, root.island.clock.getTime())
            readonly property bool isSel: root.selected === t
            width: month.width / 7
            height: Style.space(30)
            Rectangle {
              anchors.centerIn: parent
              anchors.verticalCenterOffset: -Style.space(3)
              width: Style.space(24); height: width; radius: width / 2
              color: parent.isSel ? root.island.accent : cellMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.1) : "transparent"
              border.width: parent.isToday && !parent.isSel ? 1 : 0
              border.color: root.island.accent
            }
            PlainText {
              anchors.centerIn: parent
              anchors.verticalCenterOffset: -Style.space(3)
              text: new Date(parent.t).getDate()
              font.pixelSize: Style.font.caption
              font.bold: parent.isToday || parent.isSel
              color: parent.isSel ? "#111111" : parent.inMonth ? root.island.textColor : Qt.rgba(1, 1, 1, 0.25)
            }
            Row {
              anchors.horizontalCenter: parent.horizontalCenter
              anchors.bottom: parent.bottom
              anchors.bottomMargin: Style.space(1)
              spacing: Style.space(2)
              Repeater {
                model: (root.dots || {})[String(cell.t)] || []
                Rectangle { width: Style.space(4); height: width; radius: width / 2; color: modelData }
              }
            }
            MouseArea {
              id: cellMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.selected = parent.t
            }
          }
        }
      }
    }

    // Agenda for the chosen day
    Column {
      anchors.left: month.right
      anchors.leftMargin: Style.space(14)
      anchors.right: parent.right
      spacing: Style.space(6)

      Item {
        width: parent.width
        height: Style.space(26)
        PlainText {
          anchors.left: parent.left
          anchors.right: addCal.left
          anchors.verticalCenter: parent.verticalCenter
          text: root.sameDay(root.selected, root.island.clock.getTime()) ? root.island.tr("cal.today")
            : new Date(root.selected).toLocaleDateString(root.loc, "dddd d MMM")
          font.bold: true
          font.pixelSize: Style.font.subtitle
        }
        PlainText {
          id: addCal
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          text: "\u{F0415}"
          color: addMouse.containsMouse ? root.island.textColor : root.island.subtle
          font.pixelSize: Style.font.subtitle
          MouseArea {
            id: addMouse
            anchors.fill: parent
            anchors.margins: -Style.space(4)
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.adding = true
          }
        }
      }

      // A failing link: say so here too, not only on the connect screen.
      Repeater {
        model: root.cal.problems.slice(0, 2)
        PlainText {
          width: parent.width
          text: "⚠ " + root.island.tr("cal.problem").arg(modelData.name).arg(modelData.error)
          color: root.island.bad
          font.pixelSize: Style.font.caption
          wrapMode: Text.WordWrap
          maximumLineCount: 2
          elide: Text.ElideRight
          MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.adding = true
          }
        }
      }

      // Add an event: a title, a time on this day, a length, a place. It's
      // kept on this machine and shows up here (and reminds you) like the rest.
      Chip {
        visible: !root.eventForm
        glyph: "\u{F0415}"
        tint: root.island.accent
        text: root.island.tr("cal.addEvent")
        onClicked: { root.eventForm = true; evTitle.text = ""; evLocation.text = ""; evTime.text = "09:00"; evLength.text = "60" }
      }
      Rectangle {
        visible: root.eventForm
        width: parent.width
        height: evFormCol.implicitHeight + Style.space(20)
        radius: Style.space(14)
        color: Qt.rgba(1, 1, 1, 0.06)
        Column {
          id: evFormCol
          x: Style.space(10); y: Style.space(10)
          width: parent.width - Style.space(20)
          spacing: Style.space(8)
          Column {
            width: evFormCol.width
            spacing: Style.space(3)
            PlainText { text: root.island.tr("cal.evTitle"); color: root.island.subtle; font.pixelSize: Style.font.caption }
            Rectangle {
              width: parent.width
              height: Style.space(32)
              radius: Style.space(9)
              color: Qt.rgba(1, 1, 1, 0.07)
              border.width: 1
              border.color: evTitle.activeFocus ? root.island.accent : Qt.rgba(1, 1, 1, 0.1)
              TextInput {
                id: evTitle
                anchors.fill: parent
                anchors.leftMargin: Style.space(10); anchors.rightMargin: Style.space(10)
                verticalAlignment: TextInput.AlignVCenter
                color: root.island.textColor
                selectionColor: root.island.accent
                font.pixelSize: Style.font.bodySmall
                clip: true
                maximumLength: 120
                onActiveFocusChanged: root.island.typing = activeFocus
              }
            }
          }
          Column {
            width: evFormCol.width
            spacing: Style.space(3)
            PlainText { text: root.island.tr("cal.evTime"); color: root.island.subtle; font.pixelSize: Style.font.caption }
            Rectangle {
              width: parent.width
              height: Style.space(32)
              radius: Style.space(9)
              color: Qt.rgba(1, 1, 1, 0.07)
              border.width: 1
              border.color: evTime.activeFocus ? root.island.accent : Qt.rgba(1, 1, 1, 0.1)
              TextInput {
                id: evTime
                anchors.fill: parent
                anchors.leftMargin: Style.space(10); anchors.rightMargin: Style.space(10)
                verticalAlignment: TextInput.AlignVCenter
                color: root.island.textColor
                selectionColor: root.island.accent
                font.pixelSize: Style.font.bodySmall
                clip: true
                maximumLength: 5
                onActiveFocusChanged: root.island.typing = activeFocus
              }
            }
          }
          Column {
            width: evFormCol.width
            spacing: Style.space(3)
            PlainText { text: root.island.tr("cal.evLength"); color: root.island.subtle; font.pixelSize: Style.font.caption }
            Rectangle {
              width: parent.width
              height: Style.space(32)
              radius: Style.space(9)
              color: Qt.rgba(1, 1, 1, 0.07)
              border.width: 1
              border.color: evLength.activeFocus ? root.island.accent : Qt.rgba(1, 1, 1, 0.1)
              TextInput {
                id: evLength
                anchors.fill: parent
                anchors.leftMargin: Style.space(10); anchors.rightMargin: Style.space(10)
                verticalAlignment: TextInput.AlignVCenter
                color: root.island.textColor
                selectionColor: root.island.accent
                font.pixelSize: Style.font.bodySmall
                clip: true
                maximumLength: 4
                onActiveFocusChanged: root.island.typing = activeFocus
              }
            }
          }
          Column {
            width: evFormCol.width
            spacing: Style.space(3)
            PlainText { text: root.island.tr("cal.evWhere"); color: root.island.subtle; font.pixelSize: Style.font.caption }
            Rectangle {
              width: parent.width
              height: Style.space(32)
              radius: Style.space(9)
              color: Qt.rgba(1, 1, 1, 0.07)
              border.width: 1
              border.color: evLocation.activeFocus ? root.island.accent : Qt.rgba(1, 1, 1, 0.1)
              TextInput {
                id: evLocation
                anchors.fill: parent
                anchors.leftMargin: Style.space(10); anchors.rightMargin: Style.space(10)
                verticalAlignment: TextInput.AlignVCenter
                color: root.island.textColor
                selectionColor: root.island.accent
                font.pixelSize: Style.font.bodySmall
                clip: true
                maximumLength: 120
                onActiveFocusChanged: root.island.typing = activeFocus
              }
            }
          }
          Row {
            spacing: Style.space(8)
            Chip {
              primary: true
              tint: root.island.accent
              glyph: "\u{F012C}"
              text: root.island.tr("cal.evSave")
              enabledState: evTitle.text.trim() !== "" && !eventProc.running
              onClicked: root.saveEvent()
            }
            Chip {
              tint: root.island.subtle
              text: root.island.tr("vps.cancel")
              onClicked: { root.eventForm = false; root.island.typing = false }
            }
          }
          PlainText {
            visible: root.eventError !== ""
            width: parent.width
            text: root.eventError
            color: root.island.bad
            font.pixelSize: Style.font.caption
            wrapMode: Text.WordWrap
          }
        }
      }

      PlainText {
        visible: root.agenda.length === 0
        text: root.island.tr("cal.nothing")
        color: root.island.subtle
        font.pixelSize: Style.font.bodySmall
      }

      Repeater {
        model: root.agenda.slice(0, root.agendaRows)
        Rectangle {
          readonly property bool past: !modelData.allDay && modelData.end < root.island.clock.getTime()
          readonly property bool live: !modelData.allDay && modelData.start <= root.island.clock.getTime() && modelData.end > root.island.clock.getTime()
          width: parent.width
          height: evCol.implicitHeight + Style.space(12)
          radius: Style.space(10)
          color: live ? Qt.rgba(1, 1, 1, 0.1) : Qt.rgba(1, 1, 1, 0.05)
          opacity: past ? 0.5 : 1
          Rectangle {
            x: Style.space(6)
            anchors.verticalCenter: parent.verticalCenter
            width: Style.space(3); height: parent.height - Style.space(12)
            radius: width / 2
            color: modelData.color
          }
          // Your own events can be removed (×).
          PlainText {
            id: delEvent
            visible: !!modelData.local
            anchors.right: parent.right
            anchors.rightMargin: Style.space(10)
            anchors.verticalCenter: parent.verticalCenter
            text: "\u{F0156}"
            color: delMouse.containsMouse ? root.island.bad : root.island.subtle
            font.pixelSize: Style.font.bodySmall
            MouseArea {
              id: delMouse
              anchors.fill: parent
              anchors.margins: -Style.space(6)
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: { removeProc.command = [root.island.pluginDir + "/bin/island-calendar", "event-remove", modelData.local]; removeProc.running = true }
            }
          }
          Column {
            id: evCol
            anchors.left: parent.left
            anchors.leftMargin: Style.space(16)
            anchors.right: join.visible ? join.left : (delEvent.visible ? delEvent.left : parent.right)
            anchors.rightMargin: Style.space(8)
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(1)
            PlainText {
              width: parent.width
              text: modelData.title
              font.bold: true
              font.pixelSize: Style.font.bodySmall
            }
            PlainText {
              width: parent.width
              text: (modelData.allDay ? root.island.tr("cal.allDay") : root.fmtTime(modelData.start) + " – " + root.fmtTime(modelData.end))
                + (modelData.location ? "  ·  " + modelData.location : "")
              color: root.island.subtle
              font.pixelSize: Style.font.caption
            }
          }
          Chip {
            id: join
            visible: modelData.link !== "" && !parent.past
            anchors.right: parent.right
            anchors.rightMargin: Style.space(6)
            anchors.verticalCenter: parent.verticalCenter
            primary: parent.live
            tint: modelData.color
            glyph: "\u{F0567}"
            text: root.island.tr("cal.join")
            pad: Style.space(8)
            onClicked: Quickshell.execDetached(["xdg-open", modelData.link])
          }
        }
      }
      PlainText {
        visible: root.agenda.length > root.agendaRows
        text: root.island.tr("cal.more").arg(root.agenda.length - root.agendaRows)
        color: root.island.subtle
        font.pixelSize: Style.font.caption
      }
    }
  }
}
