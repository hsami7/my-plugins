import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import "../components"
import "../IslandModel.js" as Model

// Agents: every live session, most urgent first. Click one to jump to its
// window (its own terminal, T3 Code, or the Antigravity IDE).
Item {
  id: root
  property var island

  readonly property var agents: island.agentService
  readonly property var rows: {
    var out = []
    var list = agents.agents
    for (var i = 0; i < list.length; i++) {
      var a = list[i]
      // Live sessions only: working, needing you, failed or finished just now.
      // Anything older is history and stays off this list.
      var recent = function(x) { return x.state === "working" || x.state === "waiting" || Model.isError(x, root.agents.now)
        || (x.attention && x.attention.level === "done" && root.agents.now - (x.attention.at || 0) < 15 * 60000) }
      for (var j = 0; j < a.sessions.length && out.length < 40; j++) if (recent(a.sessions[j])) out.push({ agent: a, session: a.sessions[j] })
      // T3 Code busy without hooks (e.g. Codex inside T3 not connected yet)
      if (a.id === "t3code" && a.sessions.length === 0 && a.state === "working") out.push({ agent: a, session: null })
    }
    return out
  }
  property var insights: ({})
  property string expandedSession: ""
  Process {
    id: reader
    command: [root.island.pluginDir + "/bin/island-insights"]
    stdout: StdioCollector { onStreamFinished: root.insights = Model.parseJson(this.text) || ({}) }
  }
  Timer {
    interval: 5000; repeat: true; triggeredOnStart: true
    running: root.visible && !root.island.sharing
    onTriggered: if (!reader.running) reader.running = true
  }
  property bool showAll: false
  readonly property int maxRows: showAll ? rows.length : 4

  implicitHeight: col.implicitHeight

  Column {
    id: col
    width: parent.width
    spacing: Style.space(8)

    // Ask your default agent: a request goes to a new T3 thread in your
    // assistant project, where the agent has its tools (reminders, files, ...).
    Rectangle {
      id: askBox
      width: parent.width
      height: Style.space(44)
      radius: Style.space(14)
      color: Qt.rgba(1, 1, 1, 0.06)
      border.width: 1
      border.color: askField.activeFocus ? root.island.accent : Qt.rgba(1, 1, 1, 0.04)
      property string sent: ""
      TextInput {
        id: askField
        anchors.left: parent.left
        anchors.right: sendChip.left
        anchors.leftMargin: Style.space(14)
        anchors.rightMargin: Style.space(8)
        anchors.verticalCenter: parent.verticalCenter
        color: root.island.textColor
        selectionColor: root.island.accent
        font.pixelSize: Style.font.bodySmall
        clip: true
        maximumLength: 2000
        onActiveFocusChanged: root.island.typing = activeFocus
        Keys.onReturnPressed: root.send()
        PlainText {
          anchors.fill: parent
          visible: askField.text === "" && !askField.activeFocus
          text: root.island.tr("ask.placeholder")
          color: root.island.subtle
          font.pixelSize: Style.font.bodySmall
        }
      }
      Chip {
        id: sendChip
        anchors.right: parent.right
        anchors.rightMargin: Style.space(6)
        anchors.verticalCenter: parent.verticalCenter
        primary: true
        tint: root.island.accent
        glyph: "\u{F048A}"
        text: root.island.tr("ask.send")
        enabledState: askField.text.trim() !== ""
        onClicked: root.send()
      }
    }
    PlainText {
      visible: askBox.sent !== ""
      width: parent.width
      text: askBox.sent
      color: root.island.subtle
      font.pixelSize: Style.font.caption
      wrapMode: Text.WordWrap
      maximumLineCount: 2
    }

    Process {
      id: askProc
      stdout: StdioCollector { onStreamFinished: askBox.sent = this.text.trim() ? root.island.tr("ask.sent") : "" }
      stderr: StdioCollector { onStreamFinished: if (this.text.trim()) askBox.sent = root.island.tr("ask.failed") }
    }

    function send() {
      var msg = askField.text.trim()
      if (!msg || askProc.running) return
      var project = String(root.island.opt("assistantProject", ""))
      if (!project) { askBox.sent = root.island.tr("ask.noProject"); return }
      askProc.command = [Quickshell.env("HOME") + "/.t3/bin/t3", "thread", "start", "--title", msg.slice(0, 60), project, msg]
      askProc.running = true
      askField.text = ""
      root.island.typing = false
      askField.focus = false
    }

    PlainText {
      width: parent.width
      color: root.island.subtle
      font.pixelSize: Style.font.bodySmall
      visible: !!text
      text: {
        var d = root.agents.stateData.daily || {}
        if (d.date !== Qt.formatDate(root.island.clock,"yyyy-MM-dd")) d = {}
        var parts = [], a = root.insights
        if (a.tokens != null || d.tokens != null)
          parts.push(root.island.tr("agent.tokens").arg(((a.tokens || 0)+(d.tokens || 0)).toLocaleString(root.island.locale,"f",0)))
        if (a.cost != null || d.costUsd != null) parts.push("$" + ((a.cost || 0)+(d.costUsd || 0)).toFixed(3))
        return parts.length ? root.island.tr("agent.today").arg(parts.join("   ")) : ""
      }
    }

    // A tile per agent: what it's doing, its 5-hour / weekly limits.
    Flow {
      width: parent.width
      spacing: Style.space(8)
      Repeater {
        model: root.agents.agents
        Rectangle {
          id: tile
          readonly property var a: modelData
          width: (col.width - Style.space(8)) / 2
          height: Style.space(54)
          radius: Style.space(14)
          color: tileMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.1) : Qt.rgba(1, 1, 1, 0.06)
          border.width: 1
          // Color means something: amber needs you, red failed. Working is
          // neutral (the spinner in the agent's own color says who).
          border.color: a.state === "attention" ? Qt.rgba(1, 0.75, 0.15, 0.6)
            : a.error ? Qt.rgba(root.island.bad.r, root.island.bad.g, root.island.bad.b, 0.5)
            : a.state === "working" ? Qt.rgba(1, 1, 1, 0.16)
            : Qt.rgba(1, 1, 1, 0.04)
          Behavior on color { ColorAnimation { duration: Style.duration(120) } }

          AgentIcon {
            id: mark
            x: Style.space(12)
            anchors.verticalCenter: parent.verticalCenter
            size: Style.space(20)
            source: root.island.iconUrl(tile.a.icon)
            fallback: tile.a.short.charAt(0)
            color: tile.a.color
            opacity: tile.a.state === "off" ? 0.45 : 1
          }
          Spinner {
            anchors.centerIn: mark
            size: Style.space(30)
            thickness: Style.space(1.5)
            color: tile.a.color
            visible: tile.a.state === "working" && root.island.mode === "expanded" && root.visible
          }
          Column {
            anchors.left: mark.right
            anchors.leftMargin: Style.space(10)
            anchors.right: rings.left
            anchors.rightMargin: Style.space(6)
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(1)
            PlainText {
              width: parent.width
              text: tile.a.name
              font.bold: true
              font.pixelSize: Style.font.bodySmall
            }
            PlainText {
              width: parent.width
              font.pixelSize: Style.font.caption
              color: tile.a.state === "attention" ? root.island.warn
                : tile.a.error ? root.island.bad
                : tile.a.state === "working" ? root.island.textColor : root.island.subtle
              text: {
                var isl = root.island
                if (tile.a.state === "attention") return isl.tr("agent.needsYou")
                if (tile.a.error) return isl.tr("agent.error")
                if (tile.a.state === "working")
                  return tile.a.workingSince ? isl.tr("agent.workingFor").arg(Model.elapsed(tile.a.workingSince, root.agents.now)) : isl.tr("agent.working")
                if (tile.a.state === "idle") return tile.a.running > 1 ? isl.trn("agent.running", tile.a.running) : isl.tr("agent.idle")
                return isl.tr("agent.notRunning")
              }
            }
          }
          Row {
            id: rings
            anchors.right: parent.right
            anchors.rightMargin: Style.space(10)
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(4)
            // Faded while the agent isn't running: the numbers are from its last run.
            opacity: tile.a.state === "off" ? 0.4 : 1
            Repeater {
              model: tile.a.usage ? tile.a.usage.limits : []
              Column {
                spacing: 0
                Ring {
                  size: Style.space(26)
                  thickness: Style.space(2.5)
                  value: modelData.percent
                  // Neutral until a limit gets close: color means "look at this".
                  color: Model.levelColor(modelData.percent * 100, 70, 90, Qt.rgba(1, 1, 1, 0.6), root.island.warn, root.island.bad)
                  label: Math.round(modelData.percent * 100) + ""
                  labelSize: Style.font.caption - 1
                  // percent of the limit used
                }
                PlainText {
                  anchors.horizontalCenter: parent.horizontalCenter
                  text: {
                    if (modelData.short === "Week") return root.island.tr("usage.week")
                    var h = /^(\d+)h$/.exec(String(modelData.short))
                    return h && Number(h[1]) >= 48 ? Math.round(Number(h[1]) / 24) + "d" : modelData.short
                  }
                  color: root.island.subtle
                  font.pixelSize: Style.font.caption - 1
                }
              }
            }
          }
          MouseArea {
            id: tileMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: if (tile.a.state !== "off") { root.agents.focusAgent(tile.a); root.island.collapse() }
          }
        }
      }
    }

    PlainText {
      visible: root.rows.length > 0
      text: root.island.tr("agents.sessions")
      color: root.island.subtle
      font.pixelSize: Style.font.caption
      topPadding: Style.space(2)
    }

    Repeater {
      model: root.rows.slice(0, root.maxRows)
      Rectangle {
        id: row
        readonly property var a: modelData.agent
        readonly property var s: modelData.session
        readonly property var report: s && !s.remote && root.insights.runs ? root.insights.runs[s.t3Thread] || {} : {}
        readonly property var steps: report.events && report.events.length ? report.events : s && s.timeline || []
        readonly property string st: !s ? "working"
          : s.state === "waiting" && s.attention ? "attention"
          : Model.isError(s, root.agents.now) ? "error" : s.state
        width: col.width
        height: inner.implicitHeight + Style.space(18)
        radius: Style.space(14)
        color: rowMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.1) : Qt.rgba(1, 1, 1, 0.055)
        border.width: 1
        border.color: st === "attention" ? Qt.rgba(1, 0.75, 0.15, 0.55)
          : st === "error" ? Qt.rgba(root.island.bad.r, root.island.bad.g, root.island.bad.b, 0.45)
          : Qt.rgba(1, 1, 1, 0.05)
        Behavior on color { ColorAnimation { duration: Style.duration(120) } }

        Item {
          id: markBox
          x: Style.space(12)
          y: Style.space(11)
          width: Style.space(26); height: width
          AgentIcon {
            anchors.centerIn: parent
            size: Style.space(20)
            source: root.island.iconUrl(row.s && row.s.host === "t3" && row.a.id !== "t3code" ? "t3code.png" : row.a.icon)
            fallback: row.a.short.charAt(0)
            color: row.a.color
          }
          Spinner {
            anchors.centerIn: parent
            size: Style.space(30)
            thickness: Style.space(1.5)
            color: row.a.color
            visible: row.st === "working" && root.island.mode === "expanded" && root.visible
          }
        }

        Column {
          id: inner
          z: 1
          anchors.left: markBox.right
          anchors.leftMargin: Style.space(12)
          anchors.right: parent.right
          anchors.rightMargin: Style.space(12)
          y: Style.space(9)
          spacing: Style.space(3)

          Item {
            width: parent.width
            height: title.implicitHeight
            PlainText {
              id: title
              anchors.left: parent.left
              anchors.right: pill.left
              anchors.rightMargin: Style.space(8)
              font.bold: true
              font.pixelSize: Style.font.bodySmall
              text: row.s ? Model.sessionTitle(row.s, row.a) : root.island.tr("agents.t3Busy") + "  ·  " + row.a.short
            }
            Rectangle {
              id: pill
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              height: pillText.implicitHeight + Style.space(4)
              width: pillText.implicitWidth + Style.space(14)
              radius: height / 2
              readonly property color c: row.st === "attention" ? root.island.warn
                : row.st === "error" ? root.island.bad
                : row.st === "working" ? root.island.textColor
                : root.island.subtle
              color: Qt.rgba(c.r, c.g, c.b, 0.16)
              PlainText {
                id: pillText
                anchors.centerIn: parent
                color: pill.c
                font.pixelSize: Style.font.caption
                font.bold: true
                text: {
                  var isl = root.island
                  var now = root.agents.now
                  if (row.st === "attention") {
                    var lv = row.s.attention.level
                    return lv === "permission" ? isl.tr("session.permission") : lv === "error" ? isl.tr("session.error") : isl.tr("session.question")
                  }
                  if (row.st === "error") return isl.tr("session.error") + (row.s.repeats > 1 ? "  " + isl.tr("session.repeats").arg(row.s.repeats) : "")
                  if (row.st === "working") return row.s ? isl.tr("session.workingFor").arg(Model.elapsed(row.s.started || row.s.since, now)) : isl.tr("agent.working")
                  if (row.s && row.s.attention && row.s.attention.level === "done") return isl.tr("session.doneAgo").arg(Model.elapsed(row.s.attention.at, now))
                  return isl.tr("agent.idle")
                }
              }
            }
          }

          PlainText {
            width: parent.width
            visible: text !== ""
            color: root.island.subtle
            font.pixelSize: Style.font.caption
            font.family: "monospace"
            maximumLineCount: 2
            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
            text: !row.s ? ""
              : row.s.attention && row.s.attention.message ? row.s.attention.message
              : row.st === "error" ? root.island.tr("alert.errorGeneric")
              : row.s.message || (row.steps.length && row.st === "working" ? String(row.steps[0][0]).replace(/_/g," ") : "")
          }
          PlainText {
            width: parent.width
            visible: !!text
            color: root.island.subtle
            font.pixelSize: Style.font.caption
            text: {
              var s = row.s, parts = []
              if (!s) return ""
              if (s.started && row.st !== "working") parts.push(Model.elapsed(s.started, s.state === "waiting" ? root.agents.now : s.updated))
              if (s.tokens >= 0) parts.push(root.island.tr("agent.tokens").arg(s.tokens.toLocaleString(root.island.locale, "f", 0)))
              if (s.costUsd >= 0) parts.push("$" + s.costUsd.toFixed(4))
              if (row.report.files) parts.push(root.island.tr("agent.changes").arg(row.report.files).arg(row.report.added).arg(row.report.removed))
              return parts.join("  ·  ")
            }
          }
          Column {
            width: parent.width
            visible: row.steps.length > 0 && !!row.s
            spacing: Style.space(3)
            Chip {
              text: root.island.tr("agent.timeline")
              glyph: root.expandedSession === (row.s && row.s.key) ? "−" : "+"
              onClicked: root.expandedSession = root.expandedSession === row.s.key ? "" : row.s.key
            }
            Repeater {
              model: row.s && root.expandedSession === row.s.key ? row.steps : []
              PlainText {
                width: parent.width
                color: index === 0 ? root.island.textColor : root.island.subtle
                font.pixelSize: Style.font.bodySmall
                text: Qt.formatTime(new Date(modelData[1]),"HH:mm:ss") + "    " + String(modelData[0]).replace(/_/g," ")
              }
            }
          }
        }

        MouseArea {
          z: 0
          id: rowMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            if (row.s) root.agents.focusSession(row.s)
            else root.agents.focusAgent(row.a)
            root.island.collapse()
          }
        }
      }
    }

    Chip {
      visible: root.rows.length > root.maxRows
      x: Style.space(6)
      text: root.island.tr("agents.more").arg(root.rows.length - root.maxRows)
      onClicked: root.showAll = true
    }

    // Nothing live: say so, and show what was found on this machine.
    Column {
      visible: root.rows.length === 0
      width: parent.width
      spacing: Style.space(10)
      topPadding: Style.space(4)

      PlainText {
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        color: root.island.subtle
        text: root.island.tr("agents.none")
      }
    }

    Item {
      width: parent.width
      height: root.agents.anyUnconnected ? Style.space(30) : 0
      visible: root.agents.anyUnconnected
      PlainText {
        anchors.left: parent.left
        anchors.right: connect.left
        anchors.rightMargin: Style.space(8)
        anchors.verticalCenter: parent.verticalCenter
        color: root.island.subtle
        font.pixelSize: Style.font.caption
        text: root.island.tr("agents.connectExplain")
        wrapMode: Text.WordWrap
        maximumLineCount: 2
      }
      Chip {
        id: connect
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        primary: true
        tint: root.island.accent
        glyph: "\u{F0318}"
        text: root.island.tr("agents.connect")
        onClicked: root.agents.connectAll()
      }
    }
  }
}
