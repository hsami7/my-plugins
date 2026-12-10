import QtQuick
import Quickshell
import Quickshell.Io
import "../IslandModel.js" as Model

// Discovers installed Omarchy shell plugins via `omarchy plugin list --json`
// and lets the Plugins page open, enable, or disable them.
Item {
  id: root

  property var plugins: []
  property bool loading: false
  property string busyId: ""

  function refresh() {
    if (listProc.running) return
    loading = true
    listProc.running = true
  }

  function openPlugin(id) {
    if (!id) return
    Quickshell.execDetached(["omarchy-shell", "-q", "shell", "summon", String(id), "{}"])
  }

  function toggleEnabled(id, currentlyEnabled) {
    if (!id || actionProc.running) return
    busyId = String(id)
    actionProc.command = ["omarchy", "plugin", currentlyEnabled ? "disable" : "enable", busyId]
    actionProc.running = true
  }

  function parsePlugins(raw) {
    var arr = null
    try { arr = JSON.parse(String(raw || "[]")) } catch (e) { arr = null }
    if (!Array.isArray(arr)) return []
    var out = []
    for (var i = 0; i < arr.length && i < 200; i++) {
      var p = arr[i]
      if (!p || typeof p !== "object") continue
      var id = Model.clean(p.id, 80)
      if (!id || id === "neger7lost.island") continue
      var kinds = Array.isArray(p.kinds) ? p.kinds.slice(0, 6).map(function(k) { return Model.clean(k, 20) }) : []
      var hasOverlay = kinds.indexOf("panel") >= 0 || kinds.indexOf("overlay") >= 0 || kinds.indexOf("menu") >= 0
      var hasBar = kinds.indexOf("bar-widget") >= 0
      // Can be summoned when enabled and either a panel/overlay or a bar-widget.
      out.push({
        id: id,
        name: Model.clean(p.name || id, 48),
        kinds: kinds,
        kindLabel: kinds.join(" · "),
        enabled: p.enabled === true,
        active: p.active === true,
        canDisable: p.canDisable !== false,
        firstParty: p.firstParty === true,
        hasOverlay: hasOverlay,
        hasBar: hasBar,
        openable: p.enabled === true && hasOverlay
      })
    }
    out.sort(function(a, b) {
      var sa = (a.openable ? 4 : 0) + (a.hasOverlay ? 2 : 0) + (a.enabled ? 1 : 0)
      var sb = (b.openable ? 4 : 0) + (b.hasOverlay ? 2 : 0) + (b.enabled ? 1 : 0)
      if (sb !== sa) return sb - sa
      return a.name.localeCompare(b.name)
    })
    return out
  }

  Process {
    id: listProc
    command: ["omarchy", "plugin", "list", "--json"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        root.plugins = root.parsePlugins(this.text)
        root.loading = false
      }
    }
    onExited: root.loading = false
  }

  Process {
    id: actionProc
    onExited: {
      root.busyId = ""
      root.refresh()
    }
  }

  Component.onCompleted: refresh()
}
