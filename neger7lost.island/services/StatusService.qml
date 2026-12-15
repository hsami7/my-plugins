import QtQuick
import Quickshell
import Quickshell.Io
import "../IslandModel.js" as Model

// Omarchy's own toggles and indicators, through the shell's public IPC and
// commands (the same ones the bar's indicators use):
//   do not disturb · night light · stay awake      every 5 s open, 20 s closed
//   reminders · passwordless sudo / login            every minute
Item {
  id: root

  property bool browsing: false
  property bool dnd: false
  property bool nightLight: false
  property bool stayAwake: false
  property bool remoteSession: false
  property int reminders: 0
  property string reminderText: ""
  property bool passwordlessSudo: false
  property bool passwordlessLogin: false

  // The rest of what the bar's indicators showed: network, sound, battery is
  // read live from UPower in BatteryService.
  property bool wifi: true
  property bool wifiConnected: true
  property bool bluetooth: false
  property bool muted: false
  property int volumePercent: 50

  function refresh() {
    if (!fast.running) fast.running = true
    if (!slow.running) slow.running = true
  }

  function toggle(which) {
    var cmd = which === "dnd" ? ["omarchy-shell", "-q", "notifications", "toggleDnd"]
      : which === "night" ? ["omarchy-shell", "-q", "nightlight", "toggle"]
      : which === "awake" ? ["omarchy-shell", "-q", "idle", "toggle"]
      : null
    if (!cmd) return
    // Show it at once; the next read confirms it.
    if (which === "dnd") dnd = !dnd
    else if (which === "night") nightLight = !nightLight
    else stayAwake = !stayAwake
    Quickshell.execDetached(cmd)
    confirm.restart()
  }

  function disableSecurity() {
    if (passwordlessSudo) {
      Quickshell.execDetached(["omarchy-sudo-passwordless", "--disable"])
      passwordlessSudo = false
    }
    if (passwordlessLogin) {
      Quickshell.execDetached(["omarchy-launch-floating-terminal-with-presentation", "omarchy-setup-security-passwordless-login", "--disable"])
    }
    confirm.restart()
  }

  Timer { id: confirm; interval: 700; onTriggered: if (!fast.running) fast.running = true }

  Process {
    id: fast
    command: ["sh", "-c",
      "printf '%s\\n' \"$(omarchy-shell notifications isDnd 2>/dev/null)\"; " +
      "omarchy-shell nightlight status 2>/dev/null | tr -d '\\n'; echo; " +
      "omarchy-shell idle status 2>/dev/null | tr -d '\\n'; echo; " +
      "pgrep -xu \"$(id -u)\" gliff-server >/dev/null 2>&1 && echo remote || echo -; " +
      "printf '%s\\n' \"$(nmcli -t radio wifi 2>/dev/null | head -n1)\"; " +
      "printf '%s\\n' \"$(nmcli -t -f DEVICE,TYPE,STATE device 2>/dev/null | awk -F: '$3==\"connected\" && $2==\"wifi\"{print \"wifi\"; exit}')\"; " +
      "printf '%s\\n' \"$(bluetoothctl show 2>/dev/null | grep -m1 'Powered:')\"; " +
      "printf '%s\\n' \"$(wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null)\""]
    stdout: StdioCollector {
      onStreamFinished: {
        var lines = this.text.split("\n")
        if (lines.length < 4) return
        root.dnd = lines[0].trim() === "on"
        var n = Model.parseJson(lines[1])
        if (n) root.nightLight = n.enabled === true
        var i = Model.parseJson(lines[2])
        if (i) root.stayAwake = i.stayAwake === true
        root.remoteSession = lines[3].trim() === "remote"
        var radio = (lines[4] || "").trim()
        root.wifi = radio !== "disabled"
        root.wifiConnected = (lines[5] || "").trim() === "wifi"
        root.bluetooth = /Powered:\s*yes/i.test(lines[6] || "")
        var vol = /Volume:\s*([0-9.]+)/.exec(lines[7] || "")
        root.volumePercent = vol ? Model.num(Number(vol[1]) * 100, 0, 100, 50) : 50
        root.muted = /\[MUTED\]/.test(lines[7] || "")
      }
    }
  }

  Process {
    id: slow
    command: ["sh", "-c", "omarchy-reminder show --json 2>/dev/null | tr -d '\\n'; echo; omarchy-sudo-passwordless --active >/dev/null 2>&1 && echo sudo || echo -; omarchy-setup-security-passwordless-login --active >/dev/null 2>&1 && echo login || echo -"]
    stdout: StdioCollector {
      onStreamFinished: {
        var lines = this.text.split("\n")
        var r = Model.parseJson(lines[0])
        root.reminders = r ? Model.num(r.count, 0, 1000, 0) : 0
        root.reminderText = r ? Model.clean(r.tooltip, 120) : ""
        root.passwordlessSudo = (lines[1] || "").trim() === "sudo"
        root.passwordlessLogin = (lines[2] || "").trim() === "login"
      }
    }
  }

  Timer { interval: root.browsing ? 5000 : 20000; repeat: true; running: true; triggeredOnStart: true; onTriggered: if (!fast.running) fast.running = true }
  Timer { interval: 60000; repeat: true; running: true; triggeredOnStart: true; onTriggered: if (!slow.running) slow.running = true }
}
