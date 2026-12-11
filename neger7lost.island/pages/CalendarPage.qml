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
    eventError = ""
    if (root.destination === "local")
      eventProc.command = [island.pluginDir + "/bin/island-calendar", "event-add", String(start), String(len), evTitle.text.trim(), evLocation.text.trim()]
    else
      eventProc.command = [island.pluginDir + "/bin/island-oauth", "create", root.destination, String(start), String(len), evTitle.text.trim(), evLocation.text.trim()]
    eventProc.running = true
  }

  Process {
    id: eventProc
    stdout: StdioCollector {
      onStreamFinished: {
        var d = Model.parseJson(this.text)
        if (d && d.ok) { root.eventForm = false; root.island.typing = false; root.cal.refresh(true) }
      }
    }
    stderr: StdioCollector {
      onStreamFinished: if (this.text.trim()) root.eventError = Model.clean(this.text.replace(/^island-(calendar|oauth): /, ""), 120)
    }
  }
  Process {
    id: removeProc
    onExited: root.cal.refresh(false)
  }
  property string hint: ""          // where to find the link, after a provider button
  property string confirmRemove: "" // calendar chip clicked once, waiting for a second click
  property string openKey: ""       // agenda row opened to read its full details
  // Where a new event goes: "local" (My events) or a connected account: "google" / "outlook".
  property string destination: "local"
  property bool destinationPicked: false
  property var accounts: ({})
  function refreshAccounts() { accountsProc.running = true }
  function accountReady(key) { var a = accounts[key]; return !!a && a.connected }
  Component.onCompleted: refreshAccounts()
  Process {
    id: accountsProc
    command: [island.pluginDir + "/bin/island-oauth", "status"]
    stdout: StdioCollector {
      onStreamFinished: {
        var d = Model.parseJson(this.text)
        if (d && d.accounts) root.accounts = d.accounts
        if (root.destination !== "local" && !root.accountReady(root.destination)) root.destination = "local"
        // Signed in to exactly one account: new events go there by default (once).
        if (!root.destinationPicked) {
          var ready = ["google", "outlook"].filter(function(k) { return root.accountReady(k) })
          if (ready.length === 1) { root.destination = ready[0]; root.destinationPicked = true }
        }
      }
    }
  }
  // Which account is waiting for its Client ID (from the connect screen).
  property string setupAccount: ""
  // Sign-in problems, shown in red right under the sign-in buttons.
  property string signInError: ""
  // The secret box: shown until a secret is saved, or when the user asks to change it.
  property bool secretEditing: false
  readonly property bool googleNeedsSecret: !!accounts.google && accounts.google.configured && !accounts.google.connected && (!accounts.google.secret || secretEditing)
  // Google's client secret, typed into the island and sent on stdin (never on a command line).
  Process {
    id: secretProc
    stdinEnabled: true
    property string pending: ""
    command: [island.pluginDir + "/bin/island-oauth", "secret", "google"]
    onStarted: { secretProc.write(secretProc.pending + "\n"); secretProc.pending = ""; secretProc.stdinEnabled = false }
    onExited: function(code) {
      secretProc.stdinEnabled = true
      if (code === 0) { secretField.text = ""; root.signInError = ""; root.secretEditing = false; root.refreshAccounts() }
    }
    stderr: StdioCollector {
      onStreamFinished: if (this.text.trim()) root.signInError = Model.clean(this.text.replace(/^island-oauth: /, ""), 160)
    }
  }
  Process {
    id: setupProc
    property string account: ""
    stderr: StdioCollector {
      onStreamFinished: if (this.text.trim()) root.signInError = Model.clean(this.text.replace(/^island-oauth: /, ""), 160)
    }
    onExited: function(code) {
      if (code !== 0) return
      root.setupAccount = ""
      root.refreshAccounts()
      // Saved: go straight on to the browser sign-in.
      loginProc.account = account
      loginProc.command = [root.island.pluginDir + "/bin/island-oauth", "login", account]
      loginProc.running = true
      root.hint = root.island.tr("cal.signingIn").arg(account === "google" ? "Google" : "Outlook")
    }
  }
  // Sign-in opens the browser; when it ends, pick up the new state.
  Process {
    id: loginProc
    property string account: ""
    onStarted: root.signInError = ""
    onExited: function(code) {
      root.refreshAccounts()
      if (code === 0 && account !== "") { root.destination = account; root.hint = ""; root.signInError = "" }
      else if (code !== 0 && root.signInError === "") root.signInError = root.island.tr("cal.signInFailed")
      // Google refused the secret: bring the box back so it can be replaced.
      if (code !== 0 && root.signInError.toLowerCase().indexOf("secret") >= 0) root.secretEditing = true
    }
    stderr: StdioCollector {
      onStreamFinished: if (this.text.trim()) root.signInError = Model.clean(this.text.replace(/^island-oauth: /, ""), 160)
    }
  }
  Timer {
    id: confirmTimer
    interval: 4000
    onTriggered: root.confirmRemove = ""
  }
  readonly property bool anyAccountReady: accountReady("google") || accountReady("outlook")
  readonly property bool connectView: (!cal.connected && !anyAccountReady) || adding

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
  function shiftMonth(d) { shown = new Date(shown.getFullYear(), shown.getMonth() + d, 1) }
  // Left / Right page through the months while the calendar is open and nothing is being typed.
  Shortcut { sequence: "Left"; enabled: root.visible && !root.island.typing && !root.eventForm; onActivated: root.shiftMonth(-1) }
  Shortcut { sequence: "Right"; enabled: root.visible && !root.island.typing && !root.eventForm; onActivated: root.shiftMonth(1) }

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
    // Sign in with the account itself (OAuth): the island can then add events there.
    Row {
      spacing: Style.space(8)
      Repeater {
        model: ["google", "outlook"]
        Chip {
          readonly property bool ready: root.accountReady(modelData)
          readonly property string label: modelData === "google" ? "Google" : "Outlook"
          glyph: modelData === "google" ? "\u{F02AD}" : "\u{F0D22}"
          tint: modelData === "google" ? "#60a5fa" : "#38bdf8"
          text: ready ? label + "  \u{F012C}" : root.island.tr("cal.signInWith").arg(label)
          primary: !ready
          onClicked: {
            if (ready) { root.destination = modelData; root.hint = root.accounts[modelData].email || label; return }
            if (!(root.accounts[modelData] && root.accounts[modelData].configured)) {
              // Not set up yet: ask for the client ID right here.
              root.setupAccount = modelData
              clientField.text = ""
              root.hint = ""
              clientField.forceActiveFocus()
              return
            }
            root.hint = root.island.tr("cal.signingIn").arg(label)
            loginProc.account = modelData
            loginProc.command = [root.island.pluginDir + "/bin/island-oauth", "login", modelData]
            loginProc.running = true
          }
        }
      }
    }
    Row {
      spacing: Style.space(8)
      visible: !!root.accounts.google && root.accounts.google.secret && !root.accounts.google.connected && !root.googleNeedsSecret
      Chip {
        tint: root.island.subtle
        glyph: "\u{F0219}"
        text: root.island.tr("cal.changeSecret")
        onClicked: { root.secretEditing = true; secretField.forceActiveFocus() }
      }
    }
    // Sign-in problems, in red, right here.
    PlainText {
      visible: root.signInError !== ""
      width: parent.width
      text: root.signInError
      color: root.island.bad
      font.pixelSize: Style.font.caption
      wrapMode: Text.WordWrap
      maximumLineCount: 4
      elide: Text.ElideNone
    }
    // Google's client secret, from the same Google page as the client ID.
    Rectangle {
      visible: root.googleNeedsSecret && root.setupAccount === ""
      width: parent.width
      height: secretCol.implicitHeight + Style.space(20)
      radius: Style.space(12)
      color: Qt.rgba(1, 1, 1, 0.06)
      Column {
        id: secretCol
        x: Style.space(10); y: Style.space(10)
        width: parent.width - Style.space(20)
        spacing: Style.space(6)
        PlainText {
          width: parent.width
          text: root.island.tr("cal.secretFor")
          color: root.island.subtle
          font.pixelSize: Style.font.caption
          wrapMode: Text.WordWrap
          maximumLineCount: 3
          elide: Text.ElideNone
        }
        Rectangle {
          width: parent.width
          height: Style.space(32)
          radius: Style.space(9)
          color: Qt.rgba(1, 1, 1, 0.07)
          border.width: 1
          border.color: secretField.activeFocus ? root.island.accent : Qt.rgba(1, 1, 1, 0.1)
          TextInput {
            id: secretField
            anchors.fill: parent
            anchors.leftMargin: Style.space(10); anchors.rightMargin: Style.space(10)
            verticalAlignment: TextInput.AlignVCenter
            color: root.island.textColor
            selectionColor: root.island.accent
            font.family: "monospace"
            font.pixelSize: Style.font.bodySmall
            clip: true
            maximumLength: 200
            echoMode: TextInput.Password
            onActiveFocusChanged: if (activeFocus) root.island.typing = true
            onAccepted: saveSecretChip.clicked(Qt.LeftButton)
          }
        }
        Row {
          width: parent.width
          layoutDirection: Qt.RightToLeft
          Chip {
            id: saveSecretChip
            primary: true
            tint: root.island.accent
            glyph: "\u{F012C}"
            text: root.island.tr("cal.saveSecret")
            enabledState: secretField.text.trim().length >= 8 && !secretProc.running
            onClicked: { secretProc.pending = secretField.text.trim(); secretProc.running = true }
          }
        }
      }
    }
    // Client ID for an account that isn't set up yet (not a secret; the password never comes here).
    Rectangle {
      visible: root.setupAccount !== ""
      width: parent.width
      height: clientCol.implicitHeight + Style.space(20)
      radius: Style.space(12)
      color: Qt.rgba(1, 1, 1, 0.06)
      Column {
        id: clientCol
        x: Style.space(10); y: Style.space(10)
        width: parent.width - Style.space(20)
        spacing: Style.space(6)
        PlainText {
          width: parent.width
          text: root.island.tr("cal.clientIdFor").arg(root.setupAccount === "google" ? "Google" : "Outlook")
          color: root.island.subtle
          font.pixelSize: Style.font.caption
          wrapMode: Text.WordWrap
          maximumLineCount: 3
          elide: Text.ElideNone
        }
        Rectangle {
          width: parent.width
          height: Style.space(32)
          radius: Style.space(9)
          color: Qt.rgba(1, 1, 1, 0.07)
          border.width: 1
          border.color: clientField.activeFocus ? root.island.accent : Qt.rgba(1, 1, 1, 0.1)
          TextInput {
            id: clientField
            anchors.fill: parent
            anchors.leftMargin: Style.space(10); anchors.rightMargin: Style.space(10)
            verticalAlignment: TextInput.AlignVCenter
            color: root.island.textColor
            selectionColor: root.island.accent
            font.family: "monospace"
            font.pixelSize: Style.font.bodySmall
            clip: true
            maximumLength: 200
            onActiveFocusChanged: if (activeFocus) root.island.typing = true
            onAccepted: saveClientChip.clicked(Qt.LeftButton)
          }
        }
        Row {
          width: parent.width
          layoutDirection: Qt.RightToLeft
          spacing: Style.space(8)
          Chip {
            id: saveClientChip
            primary: true
            tint: root.island.accent
            glyph: "\u{F012C}"
            text: root.island.tr("cal.saveClientId")
            enabledState: clientField.text.trim().length >= 8 && !setupProc.running
            onClicked: {
              setupProc.account = root.setupAccount
              setupProc.command = [root.island.pluginDir + "/bin/island-oauth", "setup", root.setupAccount, clientField.text.trim()]
              setupProc.running = true
            }
          }
          Chip {
            tint: root.island.subtle
            glyph: "\u{F0156}"
            text: root.island.tr("vps.cancel")
            onClicked: { root.setupAccount = ""; root.island.typing = false }
          }
        }
      }
    }
    // Where the sign-in setup steps are (the README, next to the plugin).
    Row {
      spacing: Style.space(8)
      Chip {
        glyph: "\u{F02D7}"
        tint: root.island.subtle
        text: root.island.tr("cal.setupGuide")
        onClicked: Quickshell.execDetached(["xdg-open", root.island.pluginDir + "/README.md"])
      }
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
        visible: root.cal.connected || root.anyAccountReady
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
                onClicked: root.shiftMonth(modelData.d)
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
    // The right side scrolls as one: header, form and the whole day's agenda.
    Flickable {
      id: agendaFlick
      anchors.left: month.right
      anchors.leftMargin: Style.space(14)
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.bottom: parent.bottom
      contentHeight: agendaCol.implicitHeight
      clip: true
      interactive: contentHeight > height
      boundsBehavior: Flickable.StopAtBounds
      Column {
      id: agendaCol
      width: agendaFlick.width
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
        onClicked: { root.eventForm = true; root.refreshAccounts(); evTitle.text = ""; evLocation.text = ""; evTime.text = "09:00"; evLength.text = "60" }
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
            spacing: Style.space(4)
            PlainText { text: root.island.tr("cal.evDest"); color: root.island.subtle; font.pixelSize: Style.font.caption }
            Flow {
              width: parent.width
              spacing: Style.space(6)
              Chip {
                text: root.island.tr("cal.myEvents")
                primary: root.destination === "local"
                tint: root.island.accent
                onClicked: root.destination = "local"
              }
              Repeater {
                model: ["google", "outlook"]
                Chip {
                  readonly property bool ready: root.accountReady(modelData)
                  readonly property bool configured: !!root.accounts[modelData] && root.accounts[modelData].configured
                  visible: ready || configured
                  text: ready ? root.accounts[modelData].label : root.island.tr("cal.connectAccount").arg(root.accounts[modelData] ? root.accounts[modelData].label : modelData)
                  primary: root.destination === modelData
                  tint: root.island.accent
                  onClicked: {
                    if (ready) { root.destination = modelData; return }
                    loginProc.account = modelData
                    loginProc.command = [root.island.pluginDir + "/bin/island-oauth", "login", modelData]
                    loginProc.running = true
                  }
                }
              }
            }
            PlainText {
              width: parent.width
              visible: root.destination !== "local" && root.accountReady(root.destination)
              text: root.accountReady(root.destination) ? root.island.tr("cal.evAddsTo").arg(root.accounts[root.destination].label).arg(root.accounts[root.destination].email || "") : ""
              color: root.island.subtle
              font.pixelSize: Style.font.caption
              wrapMode: Text.WordWrap
              maximumLineCount: 1000
              elide: Text.ElideNone
            }
            PlainText {
              width: parent.width
              visible: !root.accountReady("google") && !(root.accounts.google && root.accounts.google.configured) && !root.accountReady("outlook") && !(root.accounts.outlook && root.accounts.outlook.configured)
              text: root.island.tr("cal.setupHint")
              color: root.island.subtle
              font.pixelSize: Style.font.caption
              wrapMode: Text.WordWrap
              maximumLineCount: 1000
              elide: Text.ElideNone
            }
          }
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
          // Where it goes: only the local calendar takes new events.
          PlainText {
            width: evFormCol.width
            visible: root.destination === "local"
            text: root.island.tr("cal.evSavesTo")
            color: root.island.subtle
            font.pixelSize: Style.font.caption
            wrapMode: Text.WordWrap
            maximumLineCount: 1000
            elide: Text.ElideNone
          }
          Row {
            spacing: Style.space(8)
            Chip {
              primary: true
              tint: root.island.accent
              glyph: "\u{F012C}"
              text: root.destination === "local" ? root.island.tr("cal.evSave") : root.island.tr("cal.evSaveTo").arg(root.accounts[root.destination] ? root.accounts[root.destination].label : "")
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
        model: root.agenda
        Rectangle {
          readonly property bool past: !modelData.allDay && modelData.end < root.island.clock.getTime()
          readonly property bool live: !modelData.allDay && modelData.start <= root.island.clock.getTime() && modelData.end > root.island.clock.getTime()
          width: parent.width
          height: evCol.implicitHeight + Style.space(12)
          radius: Style.space(10)
          color: live ? Qt.rgba(1, 1, 1, 0.1) : Qt.rgba(1, 1, 1, 0.05)
          opacity: past ? 0.5 : 1
          readonly property string rowKey: modelData.start + "|" + modelData.title
          readonly property bool open: root.openKey === rowKey
          // Click the row to read everything about the event; click again to close.
          MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.openKey = parent.open ? "" : parent.rowKey
          }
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
              wrapMode: parent.parent.open ? Text.WordWrap : Text.NoWrap
              maximumLineCount: parent.parent.open ? 1000 : 1
              elide: parent.parent.open ? Text.ElideNone : Text.ElideRight
            }
            PlainText {
              width: parent.width
              visible: !parent.parent.open
              text: modelData.calendar + "  ·  " + (modelData.allDay ? root.island.tr("cal.allDay") : root.fmtTime(modelData.start) + " – " + root.fmtTime(modelData.end))
                + (modelData.location ? "  ·  " + modelData.location : "")
              color: root.island.subtle
              font.pixelSize: Style.font.caption
            }
            // Opened: the whole event, nothing cut off.
            Column {
              width: parent.width
              visible: parent.parent.open
              spacing: Style.space(4)
              topPadding: Style.space(2)
              PlainText {
                width: parent.width
                text: modelData.allDay ? root.island.tr("cal.allDay") : root.fmtTime(modelData.start) + " – " + root.fmtTime(modelData.end)
                color: root.island.subtle
                font.pixelSize: Style.font.caption
                wrapMode: Text.WordWrap
                maximumLineCount: 1000
                elide: Text.ElideNone
              }
              PlainText {
                width: parent.width
                visible: !!modelData.location
                text: modelData.location || ""
                color: root.island.subtle
                font.pixelSize: Style.font.caption
                wrapMode: Text.WordWrap
                maximumLineCount: 1000
                elide: Text.ElideNone
              }
              Flickable {
                id: descFlick
                width: parent.width
                visible: !!modelData.description
                height: Math.min(descText.implicitHeight, Style.space(180))
                contentWidth: width
                contentHeight: descText.implicitHeight
                clip: true
                interactive: contentHeight > height
                boundsBehavior: Flickable.StopAtBounds
                PlainText {
                  id: descText
                  width: descFlick.width
                  text: modelData.description || ""
                  color: "#e5e5e5"
                  font.pixelSize: Style.font.caption
                  wrapMode: Text.WordWrap
                  maximumLineCount: 100000
                  elide: Text.ElideNone
                }
              }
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
      }
    }
  }
}
