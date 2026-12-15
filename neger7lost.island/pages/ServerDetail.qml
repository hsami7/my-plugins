import QtQuick
import qs.Commons
import "../components"
import "../IslandModel.js" as Model

Column {
  id: root
  required property var owner
  readonly property var isl: owner.island
  readonly property string key: owner.detail
  readonly property var s: owner.sample && owner.sample.ok ? owner.sample : null
  readonly property var series: {
    var h = owner.hist || {}
    return ({cpu:h.cpu, memory:h.mem, network:h.rx, gpu:h.gpu})[key] || []
  }
  spacing: Style.space(10)
  function label(k) { return isl.tr("vps." + k) }
  function value(v) { return key === "network" ? Model.formatRate(v) : v.toFixed(1) + "%" }
  readonly property var facts: {
    if (!key || !s) return []
    var rows = []
    function add(k,v) { rows.push([label(k), String(v)]) }
    if (key === "system") {
      add("host", s.host); add("os",s.os); add("kernel",s.kernel)
      add("uptime",Model.formatDuration(s.uptime)); add("rtt", s.rtt + " ms")
      add("ssh", s.sshCount); add("procs",s.procs)
    }
    if (key === "cpu" || key === "load") {
      add("cpuCount",s.cores); add("procs",s.procs)
      for (var i=0;i<3;i++) rows.push([label("time").arg([1,5,15][i]),s.load[i].toFixed(2)])
    }
    if (key === "memory" || key === "swap") {
      var mem = key === "memory", total = mem ? s.memTotal : s.swapTotal, used = mem ? s.memUsed : s.swapUsed
      add("total",Model.formatKb(total)); add("used",Model.formatKb(used)); add("available",Model.formatKb(total-used))
    }
    if (key === "disk") s.disks.forEach(function(d) {
      rows.push([d.mount, Math.round(d.percent) + "%"])
      add("used",Model.formatKb(d.used) + " / " + Model.formatKb(d.size))
      add("available",Model.formatKb(d.size-d.used))
    })
    if (key === "network") {
      add("receive",Model.formatRate(s.rx)); add("send",Model.formatRate(s.tx))
      if (s.wifi >= 0) add("wifi",s.wifi + "%")
      add("ssh",s.sshCount)
    }
    if (key === "containers") {
      add("running",s.containers)
      if (s.names) s.names.split(" ").forEach(function(n,i) { rows.push([String(i+1),n]) })
    }
    if (key === "failed") {
      add("failed",s.failedUnits || label("noFailure"))
      if (s.failedNames) s.failedNames.split(" ").forEach(function(n,i) { rows.push([String(i+1),n]) })
    }
    if (key === "process" && owner.processInfo) {
      var p = s.top.find(function(t) { return t.pid === owner.processInfo.pid && t.name === owner.processInfo.name })
      if (!p) { rows.push([owner.processInfo.name,label("inactive")]); return rows }
      rows.push([p.name, "PID " + p.pid])
      add("cpu",p.cpu.toFixed(1)+"%"); add("memory",p.mem.toFixed(1)+"%")
      add("rss",Model.formatKb(p.rss)); add("age",Model.formatDuration(p.age))
    }
    if (key === "cpu" || key === "memory") {
      var list = s.top.slice().sort(function(a,b) { return key === "cpu" ? b.cpu-a.cpu : b.rss-a.rss })
      list.slice(0,4).forEach(function(p) { rows.push([p.name,key === "cpu" ? p.cpu.toFixed(1)+"%" : Model.formatKb(p.rss)]) })
    }
    if (series.length) {
      add("samples",series.length); add("peak",value(Math.max.apply(null,series)))
      add("mean",value(series.reduce(function(a,b) { return a+b },0)/series.length))
    }
    return rows
  }
  Row {
    spacing: Style.space(8)
    Chip { text: "‹  " + root.label("back"); onClicked: root.owner.detail = "" }
    PlainText {
      anchors.verticalCenter: parent.verticalCenter
      width: root.width - Style.space(185)
      horizontalAlignment: Text.AlignHCenter
      text: root.owner.server ? root.owner.server.name : ""
      color: root.isl.subtle
    }
    Chip { text: root.label("refresh"); onClicked: root.owner.vps.pollNow(root.owner.selected) }
  }
  PlainText {
    text: root.key ? root.label(root.key) : ""
    font.pixelSize: Style.font.display
    font.bold: true
  }
  PlainText {
    width: parent.width
    visible: !!text
    wrapMode: Text.WordWrap
    maximumLineCount: 3
    text: !root.s ? root.label("noData") : root.key === "gpu" ? root.label("gpuHint") : root.key === "reboot" ? root.label("rebootInfo") : ""
    color: root.isl.subtle
  }
  Repeater {
    model: root.series.length ? (root.key === "network" ? [root.series, root.owner.hist.tx] : [root.series]) : []
    Item {
      width: root.width; height: Style.space(84)
      Spark {
        anchors.fill: parent
        anchors.topMargin: Style.space(21)
        max: root.key === "network" ? 1e13 : 100
        values: modelData
        color: index ? "#c084fc" : "#65bcff"
      }
      PlainText {
        font.bold: true
        text: (root.key === "network" ? root.label(index ? "send" : "receive") + "  " : "") + root.value(modelData[modelData.length-1] || 0)
      }
    }
  }
  Repeater {
    model: root.facts
    Item {
      width: root.width; height: Style.space(24)
      PlainText { text: modelData[0]; width: parent.width * 0.38; color: root.isl.subtle }
      PlainText {
        width: parent.width * 0.6; anchors.right: parent.right; horizontalAlignment: Text.AlignRight
        text: modelData[1]; font.bold: true; font.features: { "tnum": 1 }
      }
    }
  }
}
