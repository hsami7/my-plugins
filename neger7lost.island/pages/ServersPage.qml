import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import "../components"
import "../IslandModel.js" as Model

// Servers: live health of your VPS over SSH. CPU, memory, disk, network,
// load, swap, containers, failed units, the busiest processes, and the
// last minute of CPU / memory as sparklines. With no server yet, a field to
// add one (user@host, key-based SSH).
Item {
  id: root
  property var island

  readonly property var vps: island.vpsService
  readonly property var servers: island.servers
  property int selected: Math.max(0, servers.findIndex(function(server) { return server.host === island.selectedServer }))
  onSelectedChanged: if (servers[selected]) island.selectedServer = servers[selected].host
  readonly property var server: servers.length ? servers[Math.min(selected, servers.length - 1)] : null
  readonly property var sample: server ? vps.samples[server.host] : null
  readonly property var hist: server ? (vps.history[server.host] || { cpu: [], mem: [], rx: [], tx: [] }) : null
  readonly property bool adding: servers.length === 0 || addMode
  property bool addMode: false
  property string addError: ""
  property bool renaming: false
  property bool renameFailed: false
  Process {
    id: renameProcess
    onExited: function(code) {
      root.renameFailed = code !== 0
      if (!code) { root.renaming = false; root.island.typing = false }
    }
  }

  property string detail: ""
  property var processInfo: null
  onServerChanged: {
    detail = ""
    if (renaming) { renaming = false; island.typing = false }
  }
  implicitHeight: adding ? addForm.implicitHeight : detail ? details.implicitHeight : view.implicitHeight
  component Inspect: MouseArea {
    required property string metric
    anchors.fill: parent
    cursorShape: Qt.PointingHandCursor
    hoverEnabled: true
    onClicked: root.detail = metric
    Rectangle { anchors.fill: parent; radius: Style.space(10); color: "#12ffffff"; visible: parent.containsMouse }
  }
  ServerDetail {
    id: details
    width: parent.width
    visible: !!root.detail
    owner: root
  }

  // Same lines as the alerts: warn at 85% of a threshold, trouble at it.
  function colorFor(p, key) {
    var th = Model.num((island.opt("thresholds", {}) || {})[key || "disk"], 1, 100, 90)
    return Model.levelColor(p, th * 0.85, th, island.good, island.warn, island.bad)
  }

  // ---------------------------------------------------------- add a server

  Process {
    id: addProc
    stdout: StdioCollector {
      onStreamFinished: {
        var d = Model.parseJson(this.text)
        if (d && d.ok) {
          root.addMode = false
          root.addError = ""
          field.text = ""
          root.island.typing = false
          root.selected = Math.max(0, (d.vps || []).length - 1)
        }
      }
    }
    stderr: StdioCollector {
      onStreamFinished: if (this.text.trim()) root.addError = Model.clean(this.text.replace(/^island-setup: /, ""), 120)
    }
  }

  function submit() {
    var raw = field.text.trim()
    var m = /^(?:ssh\s+)?(?:-p\s*(\d+)\s+)?([A-Za-z0-9._-]+@)?([A-Za-z0-9._-]+)(?::(\d+))?(?:\s+-p\s*(\d+))?$/.exec(raw)
    if (!m) { addError = island.tr("vps.badTarget"); return }
    var target = (m[2] || "") + m[3]
    var port = m[1] || m[4] || m[5] || "22"
    addError = ""
    addProc.command = [island.pluginDir + "/bin/island-setup", "vps-add", target, nameField.text.trim(), port]
    addProc.running = true
  }

  Column {
    id: addForm
    visible: root.adding
    width: parent.width
    spacing: Style.space(10)

    PlainText {
      width: parent.width
      text: root.island.tr("vps.addTitle")
      font.bold: true
      font.pixelSize: Style.font.subtitle
    }
    PlainText {
      width: parent.width
      text: root.island.tr("vps.addExplain")
      color: root.island.subtle
      font.pixelSize: Style.font.bodySmall
      wrapMode: Text.WordWrap
      maximumLineCount: 4
    }

    Row {
      width: parent.width
      spacing: Style.space(8)

      Rectangle {
        width: parent.width * 0.62
        height: Style.space(34)
        radius: Style.space(10)
        color: Qt.rgba(1, 1, 1, 0.07)
        border.width: 1
        border.color: field.activeFocus ? root.island.accent : Qt.rgba(1, 1, 1, 0.1)
        TextInput {
          id: field
          anchors.fill: parent
          anchors.leftMargin: Style.space(12)
          anchors.rightMargin: Style.space(12)
          verticalAlignment: TextInput.AlignVCenter
          color: root.island.textColor
          selectionColor: root.island.accent
          font.family: "monospace"
          font.pixelSize: Style.font.body
          clip: true
          maximumLength: 200
          onActiveFocusChanged: if (activeFocus) root.island.typing = true
          onAccepted: root.submit()
          PlainText {
            anchors.verticalCenter: parent.verticalCenter
            visible: field.text === ""
            text: "root@203.0.113.7"
            color: Qt.rgba(1, 1, 1, 0.3)
            font.family: "monospace"
          }
        }
        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.IBeamCursor
          onPressed: function(m) { root.island.typing = true; field.forceActiveFocus(); m.accepted = false }
        }
      }
      Rectangle {
        width: parent.width * 0.38 - Style.space(8)
        height: Style.space(34)
        radius: Style.space(10)
        color: Qt.rgba(1, 1, 1, 0.07)
        border.width: 1
        border.color: nameField.activeFocus ? root.island.accent : Qt.rgba(1, 1, 1, 0.1)
        TextInput {
          id: nameField
          anchors.fill: parent
          anchors.leftMargin: Style.space(12)
          anchors.rightMargin: Style.space(12)
          verticalAlignment: TextInput.AlignVCenter
          color: root.island.textColor
          selectionColor: root.island.accent
          font.family: Style.font.family
          font.pixelSize: Style.font.body
          clip: true
          maximumLength: 40
          onActiveFocusChanged: if (activeFocus) root.island.typing = true
          onAccepted: root.submit()
          PlainText {
            anchors.verticalCenter: parent.verticalCenter
            visible: nameField.text === ""
            text: root.island.tr("vps.namePlaceholder")
            color: Qt.rgba(1, 1, 1, 0.3)
          }
        }
        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.IBeamCursor
          onPressed: function(m) { root.island.typing = true; nameField.forceActiveFocus(); m.accepted = false }
        }
      }
    }

    PlainText {
      visible: root.addError !== ""
      width: parent.width
      text: root.addError
      color: root.island.bad
      font.pixelSize: Style.font.bodySmall
    }

    Row {
      spacing: Style.space(8)
      layoutDirection: Qt.RightToLeft
      width: parent.width
      Chip {
        primary: true
        tint: root.island.accent
        glyph: "\u{F0415}"
        text: root.island.tr("vps.add")
        enabledState: field.text.trim() !== "" && !addProc.running
        onClicked: root.submit()
      }
      Chip {
        visible: root.servers.length > 0 && !root.renaming
        glyph: "\u{F0156}"
        tint: root.island.subtle
        text: root.island.tr("vps.cancel")
        onClicked: { root.addMode = false; root.island.typing = false }
      }
    }
  }

  // ---------------------------------------------------------- live view

  Column {
    id: view
    visible: !root.adding && !root.detail
    width: parent.width
    spacing: Style.space(10)

    // Server switcher (several servers) + add button.
    Flow {
      width: parent.width
      spacing: Style.space(6)
      visible: root.servers.length > 0 && !root.renaming
      Repeater {
        model: root.servers
        Chip {
          readonly property int h: root.vps.health[modelData.host] === undefined ? 0 : root.vps.health[modelData.host]
          glyph: "\u{F048B}"
          tint: root.vps.samples[modelData.host] ? root.island.healthColor(h) : root.island.subtle
          text: modelData.name
          primary: false
          color: index === root.selected ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.06)
          onClicked: { if (index === root.selected && root.sample && root.sample.ok) root.detail = "system"; else root.selected = index }
        }
      }
      Item { width: 1; height: 1 }
      Chip {
        glyph: "\u{F0415}"
        tint: root.island.subtle
        onClicked: root.addMode = true
      }
      Chip {
        glyph: "\u{F03EB}"
        tint: root.island.accent
        text: root.island.tr("vps.rename")
        onClicked: {
          root.renameFailed = false
          root.renaming = true
          renameField.text = root.server.name
          renameField.forceActiveFocus()
          renameField.selectAll()
        }
      }
    }

    PlainText {
      visible: root.renaming && root.renameFailed
      text: root.island.tr("vps.renameFailed")
      color: root.island.bad
    }
    // Rename: type the new name, Enter (or Save) to keep it.
    Row {
      visible: root.renaming
      width: parent.width
      spacing: Style.space(8)
      Rectangle {
        width: parent.width - saveChip.width - cancelChip.width - Style.space(16)
        height: Style.space(34)
        radius: Style.space(10)
        color: Qt.rgba(1, 1, 1, 0.07)
        border.width: 1
        border.color: renameField.activeFocus ? root.island.accent : Qt.rgba(1, 1, 1, 0.1)
        TextInput {
          id: renameField
          anchors.fill: parent
          anchors.leftMargin: Style.space(12)
          anchors.rightMargin: Style.space(12)
          verticalAlignment: TextInput.AlignVCenter
          color: root.island.textColor
          selectionColor: root.island.accent
          font.pixelSize: Style.font.body
          clip: true
          maximumLength: 40
          onActiveFocusChanged: if (activeFocus) root.island.typing = true
          Keys.onReturnPressed: saveChip.clicked(Qt.LeftButton)
          Keys.onEscapePressed: cancelChip.clicked(Qt.LeftButton)
        }
      }
      Chip {
        id: saveChip
        enabledState: !!renameField.text.trim() && !renameProcess.running
        primary: true
        tint: root.island.accent
        text: root.island.tr("vps.save")
        onClicked: {
          var name = renameField.text.trim()
          if (!name || renameProcess.running) return
          renameProcess.command = [root.island.pluginDir + "/bin/island-setup", "vps-rename", root.server.host, name]
          renameProcess.running = true
        }
      }
      Chip {
        id: cancelChip
        text: root.island.tr("vps.cancel")
        tint: root.island.subtle
        onClicked: { root.renaming = false; root.island.typing = false }
      }
    }

    // Header: name, host, os, uptime, ping
    Item {
      width: parent.width
      height: Style.space(40)
      Inspect { metric: "system"; enabled: !!root.sample && root.sample.ok }
      Column {
        anchors.left: parent.left
        anchors.right: status.left
        anchors.rightMargin: Style.space(8)
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(2)
        PlainText {
          width: parent.width
          font.bold: true
          font.pixelSize: Style.font.subtitle
          text: root.server ? root.server.name : ""
        }
        PlainText {
          width: parent.width
          color: root.island.subtle
          font.pixelSize: Style.font.caption
          text: {
            if (!root.server) return ""
            var s = root.sample
            var parts = [root.server.host + (root.server.port !== 22 ? ":" + root.server.port : "")]
            if (s && s.ok) {
              if (s.os) parts.push(s.os)
              parts.push(root.island.tr("vps.up").arg(Model.formatDuration(s.uptime)))
            }
            return parts.join("  ·  ")
          }
        }
      }
      Rectangle {
        id: status
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        height: Style.space(24)
        width: statusText.implicitWidth + Style.space(22)
        radius: height / 2
        readonly property int h: root.server && root.vps.health[root.server.host] !== undefined ? root.vps.health[root.server.host] : 0
        readonly property color c: root.sample ? root.island.healthColor(h) : root.island.subtle
        color: Qt.rgba(c.r, c.g, c.b, 0.15)
        Rectangle {
          x: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
          width: Style.space(6); height: width; radius: width / 2
          color: status.c
        }
        PlainText {
          id: statusText
          x: Style.space(18)
          anchors.verticalCenter: parent.verticalCenter
          font.pixelSize: Style.font.caption
          font.bold: true
          color: status.c
          text: {
            var s = root.sample
            if (!s) return root.island.tr("vps.connecting")
            if (!s.ok) return root.island.tr("vps.unreachable")
            var why = root.island.serverReason(root.server, s)
            if (why) return why
            if (root.server.host === "local") return root.island.tr("vps.online")
            return root.island.tr("vps.ping").arg(Math.round(s.rtt))
          }
        }
      }
    }

    // Unreachable: the reason, and the fixes that usually help.
    Rectangle {
      visible: !!root.sample && !root.sample.ok
      width: parent.width
      height: visible ? errCol.implicitHeight + Style.space(20) : 0
      radius: Style.space(12)
      color: Qt.rgba(0.97, 0.44, 0.44, 0.1)
      border.width: 1
      border.color: Qt.rgba(0.97, 0.44, 0.44, 0.3)
      Column {
        id: errCol
        x: Style.space(12); y: Style.space(10)
        width: parent.width - Style.space(24)
        spacing: Style.space(8)
        PlainText {
          width: parent.width
          text: root.sample && !root.sample.ok ? root.sample.error : ""
          font.family: "monospace"
          font.pixelSize: Style.font.caption
          color: root.island.bad
          wrapMode: Text.WrapAnywhere
          maximumLineCount: 3
        }
        PlainText {
          width: parent.width
          visible: !!root.sample && !root.sample.ok && /denied|publickey|password/i.test(root.sample.error || "")
          text: root.island.tr("vps.keyHint")
          color: root.island.subtle
          font.pixelSize: Style.font.caption
          wrapMode: Text.WordWrap
          maximumLineCount: 3
        }
        Row {
          spacing: Style.space(6)
          Chip {
            glyph: "\u{F0450}"
            tint: root.island.textColor
            text: root.island.tr("vps.retry")
            onClicked: root.vps.pollNow(root.selected)
          }
          Chip {
            glyph: "\u{F018D}"
            tint: root.island.textColor
            text: root.island.tr("vps.copyKey")
            onClicked: Quickshell.execDetached(["xdg-terminal-exec", "ssh-copy-id", "-p", String(root.server.port), "--", root.server.host])
          }
        }
      }
    }

    // Big gauges
    Row {
      visible: !!root.sample && root.sample.ok
      width: parent.width
      Repeater {
        model: root.sample && root.sample.ok ? [
          { key: "cpu", label: root.island.tr("vps.cpu"), v: root.sample.cpu,
            detail: root.island.trn("vps.cores", root.sample.cores) },
          { key: "memory", label: root.island.tr("vps.memory"), v: root.sample.memPercent,
            detail: Model.formatKb(root.sample.memUsed) + " / " + Model.formatKb(root.sample.memTotal) },
          { key: "disk", label: root.island.tr("vps.disk"), v: root.sample.diskPercent,
            detail: root.sample.disk ? Model.formatKb(root.sample.disk.used) + " / " + Model.formatKb(root.sample.disk.size) : "" }
        ] : []
        Item {
          width: view.width / 3
          height: ringColumn.implicitHeight
          Inspect { metric: modelData.key }
          Column {
            id: ringColumn
            width: parent.width
            spacing: Style.space(4)
            Ring {
              anchors.horizontalCenter: parent.horizontalCenter
              size: Style.space(66)
              thickness: Style.space(5)
              value: modelData.v / 100
              color: root.colorFor(modelData.v, modelData.key)
              label: Math.round(modelData.v) + "%"
              labelSize: Style.font.subtitle
            }
            PlainText {
              anchors.horizontalCenter: parent.horizontalCenter
              text: modelData.label
              font.bold: true
              font.pixelSize: Style.font.bodySmall
            }
            PlainText {
              anchors.horizontalCenter: parent.horizontalCenter
              text: modelData.detail
              color: root.island.subtle
              font.pixelSize: Style.font.caption
            }
          }
        }
      }
    }

    // Sparklines: CPU and memory over the last minute or so
    Row {
      visible: !!root.sample && root.sample.ok
      width: parent.width
      spacing: Style.space(8)
      Repeater {
        model: [
          { key: "cpu", label: root.island.tr("vps.cpu"), values: root.hist ? root.hist.cpu : [], color: "#60a5fa" },
          { key: "memory", label: root.island.tr("vps.memory"), values: root.hist ? root.hist.mem : [], color: "#c084fc" }
        ].concat(root.sample && root.sample.gpu >= 0 ? [
          { key: "gpu", label: root.island.tr("vps.gpu"), values: root.hist.gpu || [], color: "#5eead4" }
        ] : [])
        Rectangle {
          width: root.sample && root.sample.gpu >= 0 ? (view.width - Style.space(16)) / 3 : (view.width - Style.space(8)) / 2
          Inspect { metric: modelData.key }
          height: Style.space(62)
          radius: Style.space(12)
          color: Qt.rgba(1, 1, 1, 0.05)
          clip: true
          Spark {
            anchors.fill: parent
            anchors.topMargin: Style.space(18)
            values: modelData.values
            color: modelData.color
            max: 100
          }
          PlainText {
            x: Style.space(10); y: Style.space(6)
            text: modelData.label
            color: root.island.subtle
            font.pixelSize: Style.font.caption
          }
          PlainText {
            anchors.right: parent.right
            anchors.rightMargin: Style.space(10)
            y: Style.space(6)
            text: modelData.values.length ? Math.round(modelData.values[modelData.values.length-1]) + "%" : "…"
            color: root.island.subtle
            font.pixelSize: Style.font.caption
          }
        }
      }
    }

    // Facts grid
    Grid {
      visible: !!root.sample && root.sample.ok
      width: parent.width
      columns: 2
      columnSpacing: Style.space(8)
      rowSpacing: Style.space(6)
      Repeater {
        model: {
          var s = root.sample
          if (!s || !s.ok) return []
          var isl = root.island
          var out = [
            { g: "\u{F0045}\u{F005D}", key: "network", k: isl.tr("vps.network"), v: "↓ " + Model.formatRate(s.rx) + "   ↑ " + Model.formatRate(s.tx), c: isl.textColor },
            { g: "\u{F061A}", key: "load", k: isl.tr("vps.load"), v: s.load.map(function(x) { return x.toFixed(2) }).join("  "),
              c: s.load[0] > s.cores ? isl.warn : isl.textColor },
            { g: "\u{F04E1}", key: "swap", k: isl.tr("vps.swap"), v: s.swapTotal > 0 ? Model.formatKb(s.swapUsed) + " / " + Model.formatKb(s.swapTotal) : isl.tr("vps.none"),
              c: s.swapPercent > 50 ? isl.warn : isl.textColor }
          ]
          if (s.containers >= 0) out.push({ g: "\u{F0868}", key: "containers", k: isl.tr("vps.containers"), v: String(s.containers), c: isl.textColor })
          if (s.failedUnits >= 0) out.push({ g: "\u{F0026}", key: "failed", k: isl.tr("vps.failed"), v: s.failedUnits > 0 && s.failedNames ? s.failedNames : String(s.failedUnits), c: s.failedUnits > 0 ? isl.bad : isl.good })
          if (s.rebootRequired) out.push({ g: "\u{F0709}", key: "reboot", k: isl.tr("vps.reboot"), v: isl.tr("vps.required"), c: isl.warn })
          return out
        }
        Rectangle {
          width: (view.width - Style.space(8)) / 2
          height: Style.space(42)
          Inspect { metric: modelData.key }
          radius: Style.space(10)
          color: Qt.rgba(1, 1, 1, 0.04)
          PlainText {
            x: Style.space(10)
            anchors.verticalCenter: parent.verticalCenter
            id: factName
            text: modelData.k
            color: root.island.subtle
            font.pixelSize: Style.font.caption
          }
          PlainText {
            anchors.right: parent.right
            anchors.rightMargin: Style.space(10)
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(0, parent.width - factName.implicitWidth - Style.space(28))
            horizontalAlignment: Text.AlignRight
            text: modelData.v
            color: modelData.c
            font.pixelSize: Style.font.caption
            font.bold: true
          }
        }
      }
    }

    // Busiest processes
    Column {
      visible: !!root.sample && root.sample.ok && root.sample.top.length > 0
      width: parent.width
      spacing: Style.space(3)
      PlainText {
        text: root.island.tr("vps.top")
        color: root.island.subtle
        font.pixelSize: Style.font.caption
      }
      Repeater {
        model: root.sample && root.sample.ok ? root.sample.top.slice(0, 3) : []
        Item {
          width: view.width
          height: Style.space(26)
          Inspect {
            metric: "process"
            onPressed: root.processInfo = modelData
          }
          Rectangle {
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            height: Style.space(2)
            radius: height / 2
            readonly property real most: root.sample && root.sample.top.length ? Math.max(0.1, root.sample.top[0].cpu) : 1
            width: Math.max(Style.space(4), parent.width * Math.min(1, modelData.cpu / most))
            color: Qt.rgba(0.38, 0.65, 0.98, 0.5)
          }
          PlainText {
            x: Style.space(6)
            anchors.verticalCenter: parent.verticalCenter
            text: modelData.name
            font.family: "monospace"
            font.pixelSize: Style.font.caption
          }
          PlainText {
            anchors.right: parent.right
            anchors.rightMargin: Style.space(6)
            anchors.verticalCenter: parent.verticalCenter
            text: root.island.tr("vps.procLine").arg(modelData.cpu.toFixed(1)).arg(modelData.mem.toFixed(1))
            color: root.island.subtle
            font.family: "monospace"
            font.pixelSize: Style.font.caption
          }
        }
      }
    }

    PlainText {
      visible: !!root.server && !!root.vps.updatedAt[root.server.host]
      width: parent.width
      horizontalAlignment: Text.AlignRight
      color: root.island.subtle
      font.pixelSize: Style.font.caption - 1
      text: root.server && root.vps.updatedAt[root.server.host]
        ? root.island.tr("vps.updated").arg(Model.elapsed(root.vps.updatedAt[root.server.host], root.island.clock.getTime()))
        : ""
    }
  }
}
