import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import "../components"

Column {
  id: root
  property var island
  property string status: ""
  function feedback(key) {
    status = island.tr(key)
    clearStatus.restart()
  }
  Timer { id: clearStatus; interval: 5000; onTriggered: root.status = "" }
  Process {
    id: paste
    command: [root.island.pluginDir + "/bin/island-clipboard", "files"]
    stdout: StdioCollector {
      onStreamFinished: if (!root.island.dropFiles(this.text)) root.feedback("shelf.empty")
    }
  }
  Shortcut {
    sequences: [StandardKey.Paste]
    enabled: root.island.shelfOpen && !device.activeFocus
    onActivated: paste.running = true
  }
  Process {
    id: send
    onExited: function(code) { root.feedback(code ? "shelf.failed" : "shelf.sent") }
  }
  property string latest: ""
  property string confirm: ""
  spacing: Style.space(10)
  function launch(command) {
    island.collapse()
    Quickshell.execDetached(command)
  }
  function fileName(url) {
    var name = url.split("/").pop()
    try { return decodeURIComponent(name) } catch (_) { return name }
  }
  function copy(url) {
    Quickshell.execDetached(["sh","-c","printf '%s\\r\\n' \"$1\" | wl-copy --type text/uri-list","sh",url])
  }
  Process {
    id: shots
    command: [root.island.pluginDir + "/bin/island-shot", "latest"]
    running: !root.island.sharing
    stdout: StdioCollector { onStreamFinished: root.latest = this.text.trim() }
  }
  Process {
    id: trash
    onExited: function(code) { if (!code) shots.running = true }
  }
  Timer { id: reset; interval: 3500; onTriggered: root.confirm = "" }
  Rectangle {
    width: root.width; height: Style.space(78); radius: Style.space(16)
    color: "#171719"
    border.color: "#21ffffff"
    Row {
      id: actions
      anchors { right: parent.right; verticalCenter: parent.verticalCenter; rightMargin: Style.space(12) }
      spacing: Style.space(6)
      Chip { text: root.island.tr("shelf.paste"); onClicked: paste.running = true }
      Chip { text: root.island.tr("shelf.close"); primary: true; tint: root.island.accent; onClicked: root.island.collapse() }
    }
    Column {
      anchors { left: parent.left; right: actions.left; verticalCenter: parent.verticalCenter; margins: Style.space(14) }
      spacing: Style.space(4)
      PlainText { width: parent.width; text: root.island.tr("shelf.drop") + "  ·  " + root.island.shelf.length + "/24"; font.bold: true }
      PlainText { width: parent.width; text: root.island.tr("shelf.hint"); font.pixelSize: Style.font.caption; color: root.island.subtle }
    }
  }
  PlainText {
    visible: !!root.status
    width: parent.width
    text: root.status
    color: root.island.accent
    font.pixelSize: Style.font.bodySmall
  }
  Repeater {
    model: root.island.shelf
    Item {
      width: root.width; height: Style.space(34)
      PlainText {
        id: file
        anchors { left: parent.left; right: buttons.left; verticalCenter: parent.verticalCenter; rightMargin: Style.space(10) }
        text: root.fileName(modelData)
        Drag.dragType: Drag.Automatic
        Drag.supportedActions: Qt.CopyAction
        Drag.mimeData: ({ "text/uri-list": modelData + "\r\n" })
        Drag.active: drag.active
        DragHandler { id: drag; target: null }
        TapHandler { onTapped: root.launch(["xdg-open",modelData]) }
      }
      Row {
        id: buttons
        spacing: Style.space(5)
        anchors.right: parent.right
        Chip { text: root.island.tr("shelf.copy"); onClicked: root.copy(modelData) }
        Chip {
          text: root.island.tr("shelf.send")
          onClicked: root.launch(["omarchy-menu-share", "file", decodeURIComponent(modelData.slice(7))])
        }
        Chip {
          visible: !!phone.onlinePhone
          text: root.island.tr("phone.send")
          enabledState: !probe.running
          onClicked: phone.shareFile(modelData)
        }
        Chip {
          glyph: "\u{F0156}"
          onClicked: root.island.shelf = root.island.shelf.filter(function(url) { return url !== modelData })
        }
      }
    }
  }
  Rectangle {
    id: phone
    property var info: ({state:"checking"})
    readonly property var onlinePhone: {
      var list = info.devices || []
      for (var i = 0; i < list.length; i++) if (list[i].state !== "offline") return list[i]
      return null
    }
    function refresh(action, deviceId, extra) {
      if (probe.running) return
      var cmd = [root.island.pluginDir + "/bin/island-phone"]
      if (action) cmd.push(action, deviceId)
      if (extra) cmd.push(extra)
      probe.pendingAction = action || ""
      probe.command = cmd
      probe.running = true
    }
    function shareFile(filePath) {
      if (!onlinePhone) return
      refresh("share", onlinePhone.id, filePath)
    }
    Component.onCompleted: refresh()
    Timer {
      interval: 5000
      repeat: true
      running: root.island.shelfOpen && phone.info.state !== "missing"
      onTriggered: phone.refresh()
    }
    Process {
      id: probe
      property string pendingAction: ""
      onExited: function(code) {
        if (pendingAction === "ring" && !code) root.feedback("phone.ringing")
        else if (pendingAction === "share" && !code) root.feedback("phone.sent")
        pendingAction = ""
      }
      stdout: StdioCollector {
        onStreamFinished: {
          try { phone.info = JSON.parse(this.text) }
          catch (_) { phone.info = {state:"error"} }
        }
      }
    }
    width: parent.width
    height: phoneBody.implicitHeight + Style.space(24)
    radius: Style.space(16)
    color: "#151517"
    Column {
      id: phoneBody
      x: Style.space(14); y: Style.space(12)
      width: parent.width - x * 2
      spacing: Style.space(7)
      Item {
        width: parent.width; height: manage.height
        PlainText {
          anchors.verticalCenter: parent.verticalCenter
          text: root.island.tr("phone.title")
          font.bold: true
        }
        Chip {
          id: manage
          anchors.right: parent.right
          text: phone.info.state === "missing" ? root.island.tr("phone.refresh") : "KDE Connect ↗"
          onClicked: {
            if (phone.info.state === "missing") phone.refresh()
            else root.launch(["uwsm-app", "--", "kdeconnect-app"])
          }
        }
      }
      Repeater {
        model: phone.info.devices || []
        Item {
          width: phoneBody.width; height: deviceActions.height
          PlainText {
            anchors { left: parent.left; right: deviceActions.left; rightMargin: Style.space(8); verticalCenter: parent.verticalCenter }
            text: modelData.name + "  ·  " + root.island.tr("phone." + modelData.state)
              + (modelData.battery !== null && modelData.battery !== undefined
                 ? "  ·  " + modelData.battery + "%" + (modelData.charging ? " ⚡" : "") : "")
            color: modelData.state === "auto" ? root.island.accent : root.island.textColor
          }
          Row {
            id: deviceActions
            anchors.right: parent.right
            spacing: Style.space(6)
            Chip {
              visible: modelData.state !== "offline"
              text: root.island.tr("phone.ring")
              enabledState: !probe.running
              onClicked: phone.refresh("ring", modelData.id)
            }
            Chip {
              id: toggle
              readonly property bool pause: modelData.enabled && modelData.state !== "manual"
              text: root.island.tr(pause ? "phone.pause" : "phone.enable")
              enabledState: !probe.running
              onClicked: phone.refresh(pause ? "pause" : "enable", modelData.id)
            }
          }
        }
      }
      PlainText {
        width: parent.width
        text: root.island.tr("phone." + phone.info.state)
        font.pixelSize: Style.font.bodySmall
        color: root.island.subtle
        wrapMode: Text.WordWrap
        maximumLineCount: 4
      }
    }
  }
  Rectangle {
    width: parent.width
    height: Style.space(95)
    color: "#151517"; radius: Style.space(16)
    PlainText {
      x: Style.space(14); y: Style.space(14)
      text: root.island.tr("shelf.devices")
      font.bold: true
    }
    Chip {
      anchors { top: parent.top; right: parent.right; margins: Style.space(9) }
      text: root.island.tr("shelf.receive")
      glyph: "\u{F01DA}"
      onClicked: root.launch(["uwsm-app", "--", "localsend"])
    }
    Row {
      x: Style.space(12); y: Style.space(49)
      width: parent.width - Style.space(24)
      spacing: Style.space(8)
      Rectangle {
        width: parent.width - sendButton.width - parent.spacing
        height: Style.space(32); radius: Style.space(10)
        color: "#232326"
        border.color: device.activeFocus ? root.island.accent : "transparent"
        TextInput {
          id: device
          anchors.fill: parent; anchors.leftMargin: Style.space(10); anchors.rightMargin: Style.space(10)
          verticalAlignment: TextInput.AlignVCenter
          font.pixelSize: Style.font.bodySmall
          color: root.island.textColor
          maximumLength: 100
          clip: true
          PlainText {
            anchors.verticalCenter: parent.verticalCenter
            visible: !device.text
            text: root.island.tr("shelf.device")
            font.pixelSize: Style.font.bodySmall
            color: root.island.subtle
          }
        }
      }
      Chip {
        id: sendButton
        anchors.verticalCenter: parent.verticalCenter
        enabledState: !!device.text.trim() && !send.running
        text: send.running ? "…" : root.island.tr("shelf.sendText")
        onClicked: {
          send.command = [root.island.pluginDir + "/bin/island-clipboard", "send", device.text.trim()]
          send.running = true
        }
      }
    }
  }
  Flow {
    width: root.width
    spacing: Style.space(6)
    Chip {
      text: root.island.tr("shelf.clipboard")
      glyph: "\u{F0163}"
      onClicked: root.launch(["omarchy-menu-clipboard"])
    }
    Chip {
      text: root.island.tr("shelf.capture")
      glyph: "\u{F0100}"
      onClicked: root.launch(["sh","-c","sleep .35; exec omasnap region --save"])
    }
    Chip {
      text: root.island.tr(root.island.recording ? "shelf.stop" : "shelf.record")
      glyph: "\u{F044A}"
      tint: root.island.bad
      onClicked: root.launch(["omarchy-capture-screenrecording",root.island.recording ? "--stop-recording" : "--fullscreen"])
    }
  }
  Column {
    visible: !!root.latest && !root.island.sharing
    width: parent.width
    spacing: Style.space(8)
    PlainText { text: root.island.tr("shelf.latest"); font.bold: true }
    Image {
      width: parent.width; height: Style.space(158)
      fillMode: Image.PreserveAspectFit; asynchronous: true; sourceSize.width: 880
      source: parent.visible ? root.latest : ""
      TapHandler { onTapped: root.launch(["xdg-open",root.latest]) }
    }
    Row {
      spacing: Style.space(7)
      Chip { text: root.island.tr("shelf.copy"); onClicked: Quickshell.execDetached([root.island.pluginDir+"/bin/island-shot","copy",root.latest]) }
      Chip { text: root.island.tr("shelf.edit"); onClicked: root.launch([root.island.pluginDir+"/bin/island-shot","edit",root.latest]) }
      Chip {
        visible: !!phone.onlinePhone
        text: root.island.tr("phone.send")
        enabledState: !probe.running
        onClicked: phone.shareFile(root.latest)
      }
      Chip {
        text: root.island.tr(root.confirm === root.latest ? "shelf.confirm" : "shelf.trash")
        tint: root.island.bad
        onClicked: {
          if (root.confirm !== root.latest) { root.confirm = root.latest; reset.restart(); return }
          root.confirm = ""
          trash.command = [root.island.pluginDir+"/bin/island-shot","trash",root.latest]
          trash.running = true
        }
      }
    }
  }
}
