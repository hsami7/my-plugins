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
  property int selected: 0
  readonly property var server: servers.length ? servers[Math.min(selected, servers.length - 1)] : null
  readonly property var sample: server ? vps.samples[server.host] : null
  readonly property var hist: server ? (vps.history[server.host] || { cpu: [], mem: [], rx: [], tx: [] }) : null
  readonly property bool adding: servers.length === 0 || addMode
  property bool addMode: false
  property string addError: ""
  property bool renaming: false
  property bool confirmRemove: false
  property bool menuOpen: false
  property string pendingPower: ""   // "reboot" | "poweroff": waiting for the second press
  readonly property bool isLaptop: !!server && server.host === "local"

  implicitHeight: adding ? addForm.implicitHeight : view.implicitHeight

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
        visible: root.servers.length > 0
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
    visible: !root.adding
    width: parent.width
    spacing: Style.space(10)

    // Server switcher (several servers) + add button.
    Row {
      width: parent.width
      spacing: Style.space(6)
      visible: root.servers.length > 0
      Repeater {
        model: root.servers
        Chip {
          readonly property int h: root.vps.health[modelData.host] === undefined ? 0 : root.vps.health[modelData.host]
          glyph: "\u{F048B}"
          tint: root.vps.samples[modelData.host] ? root.island.healthColor(h) : root.island.subtle
          text: modelData.name
          primary: false
          color: index === root.selected ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.06)
          onClicked: root.selected = index
        }
      }
      Item { width: 1; height: 1 }
      Chip {
        glyph: "\u{F0415}"
        tint: root.island.subtle
        onClicked: root.addMode = true
      }
    }

    // The server's actions sit behind "⋯", so nothing happens by accident.
    // Remove and power off ask for a second press (within 4 s).
    Timer { id: confirmTimer; interval: 4000; onTriggered: { root.confirmRemove = false; root.pendingPower = "" } }

    function powerAction(action) {
      if (pendingPower !== action) { pendingPower = action; confirmTimer.restart(); return }
      pendingPower = ""
      confirmTimer.stop()
      var s = server
      menuOpen = false
      Quickshell.execDetached([island.pluginDir + "/bin/island-power", s.host, action, String(s.port || 22)])
    }

    function removeServer() {
      if (!confirmRemove) { confirmRemove = true; confirmTimer.restart(); return }
      confirmRemove = false
      confirmTimer.stop()
      menuOpen = false
      Quickshell.execDetached([island.pluginDir + "/bin/island-setup", "vps-remove", server.host])
      selected = 0
    }

    Row {
      visible: !!root.server && !root.renaming
      width: parent.width
      spacing: Style.space(6)
      Item { width: parent.width - menuChip.width - Style.space(6); height: 1 }
      Chip {
        id: menuChip
        glyph: "\u{F0140}"
        tint: root.island.textColor
        text: root.island.tr("vps.more")
        onClicked: { root.menuOpen = !root.menuOpen; root.confirmRemove = false; root.pendingPower = "" }
      }
    }

    // The menu: one line each, the risky ones last and in red.
    Rectangle {
      visible: root.menuOpen && !!root.server && !root.renaming
      width: parent.width
      height: visible ? menuCol.implicitHeight + Style.space(12) : 0
      radius: Style.space(14)
      color: Qt.rgba(1, 1, 1, 0.07)
      border.width: 1
      border.color: Qt.rgba(1, 1, 1, 0.08)
      Column {
        id: menuCol
        x: Style.space(6); y: Style.space(6)
        width: parent.width - Style.space(12)
        spacing: Style.space(2)
        Repeater {
          model: [
            { key: "rename", glyph: "\u{F03EB}", label: root.island.tr("vps.rename"), tint: "text", show: true },
            { key: "remove", glyph: "\u{F0156}", label: root.confirmRemove ? root.island.tr("vps.removeConfirm").arg(root.server ? root.server.name : "") : root.island.tr("vps.remove"), tint: "bad", show: !root.isLaptop },
            { key: "reboot", glyph: "\u{F0453}", label: root.pendingPower === "reboot" ? root.island.tr("power.confirmReboot") : root.island.tr("power.reboot"), tint: "text", show: true },
            { key: "poweroff", glyph: "\u{F0425}", label: root.pendingPower === "poweroff" ? root.island.tr("power.confirmOff") : root.island.tr("power.off"), tint: "bad", show: true }
          ]
          Rectangle {
            visible: modelData.show
            width: menuCol.width
            height: visible ? Style.space(36) : 0
            radius: Style.space(10)
            color: itemMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.1) : "transparent"
            PlainText {
              x: Style.space(10)
              anchors.verticalCenter: parent.verticalCenter
              text: modelData.glyph
              color: modelData.tint === "bad" ? root.island.bad : root.island.textColor
              font.pixelSize: Style.font.subtitle
            }
            PlainText {
              x: Style.space(40)
              anchors.verticalCenter: parent.verticalCenter
              anchors.right: parent.right
              anchors.rightMargin: Style.space(10)
              text: modelData.label
              elide: Text.ElideRight
              color: modelData.tint === "bad" ? root.island.bad : root.island.textColor
              font.pixelSize: Style.font.bodySmall
              font.bold: modelData.key === "remove" || modelData.key === "poweroff" ? root.confirmRemove || root.pendingPower !== "" : false
            }
            MouseArea {
              id: itemMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: {
                if (modelData.key === "rename") { root.menuOpen = false; root.renaming = true; renameField.text = root.server.name; renameField.forceActiveFocus() }
                else if (modelData.key === "remove") root.removeServer()
                else root.powerAction(modelData.key === "reboot" ? "reboot" : "poweroff")
              }
            }
          }
        }
      }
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
        primary: true
        tint: root.island.accent
        text: root.island.tr("vps.save")
        onClicked: {
          var name = renameField.text.trim()
          if (name) Quickshell.execDetached([root.island.pluginDir + "/bin/island-setup", "vps-rename", root.server.host, name])
          root.renaming = false
          root.island.typing = false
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
            onClicked: root.vps.pollNow()
          }
          Chip {
            glyph: "\u{F018D}"
            tint: root.island.textColor
            text: root.island.tr("vps.copyKey")
            onClicked: Quickshell.execDetached(["xdg-terminal-exec", "ssh-copy-id", "-p", String(root.server.port), "--", root.server.host])
          }
          Chip {
            glyph: "\u{F0156}"
            tint: root.island.bad
            text: root.island.tr("vps.remove")
            onClicked: Quickshell.execDetached([root.island.pluginDir + "/bin/island-setup", "vps-remove", root.server.host])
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
        Column {
          width: view.width / 3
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

    // Sparklines: CPU and memory over the last minute or so
    Row {
      visible: !!root.sample && root.sample.ok
      width: parent.width
      spacing: Style.space(8)
      Repeater {
        model: [
          { label: root.island.tr("vps.cpu"), values: root.hist ? root.hist.cpu : [], color: "#60a5fa" },
          { label: root.island.tr("vps.memory"), values: root.hist ? root.hist.mem : [], color: "#c084fc" }
        ]
        Rectangle {
          width: (view.width - Style.space(8)) / 2
          height: Style.space(52)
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
            text: modelData.values.length < 5 ? root.island.tr("vps.collecting") : root.island.tr("vps.lastMinute")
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
            { g: "\u{F0045}\u{F005D}", k: isl.tr("vps.network"), v: "↓ " + Model.formatRate(s.rx) + "   ↑ " + Model.formatRate(s.tx), c: isl.textColor },
            { g: "\u{F061A}", k: isl.tr("vps.load"), v: s.load.map(function(x) { return x.toFixed(2) }).join("  "),
              c: s.load[0] > s.cores ? isl.warn : isl.textColor },
            { g: "\u{F04E1}", k: isl.tr("vps.swap"), v: s.swapTotal > 0 ? Model.formatKb(s.swapUsed) + " / " + Model.formatKb(s.swapTotal) : isl.tr("vps.none"),
              c: s.swapPercent > 50 ? isl.warn : isl.textColor }
          ]
          if (s.containers >= 0) out.push({ g: "\u{F0868}", k: isl.tr("vps.containers"), v: String(s.containers), c: isl.textColor })
          if (s.failedUnits >= 0) out.push({ g: "\u{F0026}", k: isl.tr("vps.failed"), v: s.failedUnits > 0 && s.failedNames ? s.failedNames : String(s.failedUnits), c: s.failedUnits > 0 ? isl.bad : isl.good })
          if (s.rebootRequired) out.push({ g: "\u{F0709}", k: isl.tr("vps.reboot"), v: isl.tr("vps.required"), c: isl.warn })
          return out
        }
        Rectangle {
          width: (view.width - Style.space(8)) / 2
          height: Style.space(30)
          radius: Style.space(10)
          color: Qt.rgba(1, 1, 1, 0.04)
          PlainText {
            x: Style.space(10)
            anchors.verticalCenter: parent.verticalCenter
            text: modelData.k
            color: root.island.subtle
            font.pixelSize: Style.font.caption
          }
          PlainText {
            anchors.right: parent.right
            anchors.rightMargin: Style.space(10)
            anchors.verticalCenter: parent.verticalCenter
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
          height: Style.space(18)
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
