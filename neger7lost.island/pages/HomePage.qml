import QtQuick
import Quickshell
import qs.Commons
import "../components"
import "../IslandModel.js" as Model

// Home: a glance, nothing more.
//   the time, the date, the weather
//   what's next: your next event and the next prayer
//   a pill for each thing that's live (agents, music, timer, server, headset)
// Everything else has its own page; every tile and pill opens it.
Item {
  id: root
  property var island

  readonly property var agents: island.agentService
  readonly property var today: island.todayService
  readonly property var cal: island.calendarService
  readonly property real now: island.clock.getTime()
  readonly property int gap: Style.space(8)
  readonly property real half: (width - gap) / 2

  implicitHeight: col.implicitHeight

  function untilText(ms) {
    var m = Math.round((ms - now) / 60000)
    if (m <= 0) return island.tr("cal.now")
    var h = Math.floor(m / 60)
    return h > 0 ? island.tr("prayer.hm").arg(h).arg(m % 60) : island.tr("prayer.m").arg(m)
  }
  // Agent sessions that need you, are working, or just failed: one row each
  // (at most 3 here, the rest on the AI page). Needs-you first, then errors.
  readonly property var liveRows: {
    var out = []
    var list = agents.agents
    var t = agents.now
    for (var i = 0; i < list.length; i++) {
      var a = list[i]
      var live = a.sessions.filter(function(x) {
        return x.state === "working" || (x.state === "waiting" && x.attention) || Model.isError(x, t)
      })
      if (!live.length) {
        if (a.state === "working" || a.state === "attention") out.push({ a: a, s: null, rank: a.state === "attention" ? 3 : 1 })
        continue
      }
      for (var j = 0; j < live.length; j++) {
        var s = live[j]
        out.push({ a: a, s: s, rank: s.state === "waiting" ? 3 : Model.isError(s, t) ? 2 : 1 })
      }
    }
    out.sort(function(x, y) { return y.rank - x.rank })
    return out
  }

  function fmtTime(ms) { return new Date(ms).toLocaleTimeString(island.locale, island.locale.timeFormat(Locale.ShortFormat)) }

  component Tile: Rectangle {
    id: tile
    property bool hot: false
    signal activated()
    radius: Style.space(14)
    color: tileMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.1) : Qt.rgba(1, 1, 1, 0.06)
    border.width: 1
    border.color: hot ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.04)
    Behavior on color { ColorAnimation { duration: Style.duration(120) } }
    MouseArea {
      id: tileMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: tile.activated()
    }
  }

  // A live thing, as a pill that opens its page.
  component Pill: Rectangle {
    id: pill
    property string glyph: ""
    property string icon: ""
    property color tint: "#ffffff"
    property string text: ""
    property real maxWidth: 400
    property bool clickable: true
    signal activated()
    height: Style.space(30)
    width: Math.min(pillRow.implicitWidth + Style.space(22), maxWidth)
    radius: height / 2
    color: pillMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.11) : Qt.rgba(1, 1, 1, 0.06)
    Row {
      id: pillRow
      anchors.verticalCenter: parent.verticalCenter
      x: Style.space(11)
      spacing: Style.space(7)
      AgentIcon {
        visible: pill.icon !== ""
        anchors.verticalCenter: parent.verticalCenter
        size: Style.space(15)
        source: pill.icon
        color: pill.tint
      }
      PlainText {
        visible: pill.glyph !== ""
        anchors.verticalCenter: parent.verticalCenter
        text: pill.glyph
        color: pill.tint
        font.pixelSize: Style.font.bodySmall
      }
      PlainText {
        anchors.verticalCenter: parent.verticalCenter
        text: pill.text
        font.pixelSize: Style.font.caption
        font.bold: true
        width: Math.min(implicitWidth, pill.maxWidth - Style.space(60))
      }
    }
    MouseArea {
      id: pillMouse
      anchors.fill: parent
      hoverEnabled: pill.clickable
      enabled: pill.clickable
      cursorShape: Qt.PointingHandCursor
      onClicked: pill.activated()
    }
  }

  Column {
    id: col
    width: parent.width
    spacing: root.gap

    // ------------------------------------------------ time · weather
    Item {
      width: parent.width
      height: Style.space(58)

      Column {
        anchors.left: parent.left
        anchors.leftMargin: Style.space(4)
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(2)
        PlainText {
          text: root.island.clock.toLocaleTimeString(root.island.locale, root.island.locale.timeFormat(Locale.ShortFormat))
          font.pixelSize: Style.font.displayLarge + Style.space(4)
          font.bold: true
        }
        PlainText {
          text: root.island.clock.toLocaleDateString(root.island.locale, "dddd, d MMMM")
          color: root.island.subtle
          font.pixelSize: Style.font.bodySmall
        }
      }

      Item {
        id: weatherBox
        visible: !!root.today.weather
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: weatherRow.implicitWidth
        height: weatherRow.implicitHeight
        readonly property var w: root.today.weather
        readonly property var info: w ? Model.weatherInfo(w.code, w.day) : null
        Row {
          id: weatherRow
          spacing: Style.space(10)
          PlainText {
            anchors.verticalCenter: parent.verticalCenter
            text: weatherBox.info ? weatherBox.info.glyph : ""
            font.pixelSize: Style.font.displayLarge
            color: weatherBox.w && weatherBox.w.day ? "#fcd34d" : "#c4b5fd"
          }
          Column {
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(1)
            PlainText {
              text: weatherBox.w && weatherBox.info ? weatherBox.w.temp + "°  " + weatherBox.info.text : ""
              font.bold: true
              font.pixelSize: Style.font.subtitle
            }
            PlainText {
              text: weatherBox.w ? root.island.tr("weather.hl").arg(weatherBox.w.max).arg(weatherBox.w.min) : ""
              color: root.island.subtle
              font.pixelSize: Style.font.caption
            }
          }
        }
        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: root.island.page = "weather"
        }
      }
    }

    // ------------------------------------------------ now
    // Whatever is running, controllable from here in one click: the AI
    Column {
      width: parent.width
      spacing: Style.space(6)
      visible: root.island.recording || !!root.island.live.download || Object.keys(root.island.live.jobs).length > 0
      PlainText {
        visible: root.island.recording
        text: root.island.tr("activity.recording") + "   " + root.island.recordingTime
        color: root.island.bad
      }
      PlainText {
        visible: !!root.island.live.download
        text: root.island.tr("activity.download") + "   " + root.island.live.download
      }
      Repeater {
        model: Object.keys(root.island.live.jobs)
        Column {
          width: parent.width
          spacing: Style.space(4)
          readonly property var job: root.island.live.jobs[modelData] || null
          PlainText {
            width: parent.width
            text: parent.job ? root.island.tr("activity." + parent.job.kind) + "   " + parent.job.progress + "%   " + parent.job.id : ""
          }
          Rectangle {
            width: parent.width; height: Style.space(4); radius: height / 2
            color: root.island.faint
            Rectangle {
              width: parent.width * (parent.parent.job ? parent.parent.job.progress / 100 : 0)
              height: parent.height; radius: height / 2; color: root.island.accent
              Behavior on width { NumberAnimation { duration: root.island.motionTime(180) } }
            }
          }
        }
      }
    }

    // sessions (click goes to the session itself), the player, the timer.
    Column {
      id: nowCol
      width: parent.width
      spacing: Style.space(6)
      visible: root.liveRows.length > 0 || !!root.island.player || root.island.timerService.active

      Repeater {
        model: root.liveRows.slice(0, 3)
        Rectangle {
          id: sessRow
          readonly property var a: modelData.a
          readonly property var s: modelData.s
          readonly property bool needsYou: s ? s.state === "waiting" : a.state === "attention"
          readonly property bool failed: !needsYou && !!s && Model.isError(s, root.agents.now)
          width: nowCol.width
          height: Style.space(46)
          radius: Style.space(14)
          color: sessMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.11) : Qt.rgba(1, 1, 1, 0.06)
          border.width: 1
          border.color: needsYou ? Qt.rgba(root.island.warn.r, root.island.warn.g, root.island.warn.b, 0.5)
            : failed ? Qt.rgba(root.island.bad.r, root.island.bad.g, root.island.bad.b, 0.45)
            : Qt.rgba(1, 1, 1, 0.04)
          Behavior on color { ColorAnimation { duration: Style.duration(120) } }

          Item {
            id: sessMark
            x: Style.space(10)
            anchors.verticalCenter: parent.verticalCenter
            width: Style.space(28); height: width
            AgentIcon {
              anchors.centerIn: parent
              size: Style.space(17)
              source: root.island.iconUrl(sessRow.a.icon)
              fallback: sessRow.a.short.charAt(0)
              color: sessRow.a.color
            }
            Spinner {
              anchors.centerIn: parent
              visible: !sessRow.needsYou && !sessRow.failed && root.visible
              size: parent.width
              thickness: 1.5
              color: sessRow.a.color
            }
            Rectangle {
              anchors.fill: parent
              visible: sessRow.needsYou || sessRow.failed
              radius: width / 2
              color: "transparent"
              border.width: 1.5
              border.color: sessRow.failed ? root.island.bad : root.island.warn
            }
          }
          Column {
            anchors.left: sessMark.right
            anchors.leftMargin: Style.space(10)
            anchors.right: goGlyph.left
            anchors.rightMargin: Style.space(8)
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(1)
            PlainText {
              width: parent.width
              font.bold: true
              font.pixelSize: Style.font.bodySmall
              text: Model.sessionTitle(sessRow.s, sessRow.a)
            }
            PlainText {
              width: parent.width
              font.pixelSize: Style.font.caption
              color: sessRow.needsYou ? root.island.warn : sessRow.failed ? root.island.bad : root.island.subtle
              text: {
                var isl = root.island
                var att = sessRow.s ? sessRow.s.attention : sessRow.a.attention
                if (sessRow.needsYou) return att && att.message ? att.message : isl.tr("agent.needsYou")
                var more = sessRow.s && sessRow.s.repeats > 1 ? "  " + isl.tr("session.repeats").arg(sessRow.s.repeats) : ""
                if (sessRow.failed) return (att && att.message ? att.message : isl.tr("agent.error")) + more
                var since = sessRow.s ? sessRow.s.since : sessRow.a.workingSince
                return since ? isl.tr("agent.workingFor").arg(Model.elapsed(since, root.agents.now)) : isl.tr("agent.working")
              }
            }
          }
          PlainText {
            id: goGlyph
            anchors.right: parent.right
            anchors.rightMargin: Style.space(12)
            anchors.verticalCenter: parent.verticalCenter
            text: "\u{F0142}"
            color: root.island.subtle
            font.pixelSize: Style.font.subtitle
          }
          MouseArea {
            id: sessMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              if (sessRow.s) root.agents.focusSession(sessRow.s)
              else root.agents.focusAgent(sessRow.a)
              root.island.collapse()
            }
          }
        }
      }
      PlainText {
        visible: root.liveRows.length > 3
        x: Style.space(6)
        text: root.island.tr("home.moreAgents").arg(root.liveRows.length - 3)
        color: root.island.subtle
        font.pixelSize: Style.font.caption
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.island.page = "ai" }
      }

      // The player, iOS-style: artwork, title, and the transport right here.
      Rectangle {
        id: mediaRow
        readonly property var p: root.island.player
        visible: !!p
        width: nowCol.width
        height: Style.space(70)
        radius: Style.space(18)
        color: Qt.rgba(1, 1, 1, 0.07)
        clip: true
        Artwork {
          id: mediaArt
          MouseArea {
            anchors.fill: parent
            onClicked: root.island.page = "media"
            onWheel: function(e) { root.island.adjustVolume(e.angleDelta.y > 0 ? 0.05 : -0.05) }
          }
          x: Style.space(10)
          anchors.verticalCenter: parent.verticalCenter
          width: Style.space(50); height: width
          radius: Style.space(12)
          color: Qt.rgba(1, 1, 1, 0.08)
          clip: true
          Image {
            anchors.fill: parent
            source: mediaRow.p ? (mediaRow.p.trackArtUrl || "") : ""
            fillMode: Image.PreserveAspectCrop
            sourceSize.width: 120; sourceSize.height: 120
            asynchronous: true
          }
          PlainText {
            anchors.centerIn: parent
            visible: !mediaRow.p || !mediaRow.p.trackArtUrl
            text: "\u{F075A}"
            color: root.island.subtle
          }
        }
        // Tapping the title and artist opens the full player.
        MouseArea {
          anchors.left: mediaArt.right
          anchors.leftMargin: Style.space(10)
          anchors.right: transport.left
          anchors.top: parent.top
          anchors.bottom: parent.bottom
          cursorShape: Qt.PointingHandCursor
          onClicked: root.island.page = "media"
          Column {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            spacing: Style.space(2)
            PlainText {
              width: parent.width
              font.bold: true
              font.pixelSize: Style.font.bodySmall
              text: mediaRow.p ? (mediaRow.p.trackTitle || mediaRow.p.identity || "") : ""
            }
            PlainText {
              width: parent.width
              font.pixelSize: Style.font.caption
              color: root.island.subtle
              text: mediaRow.p ? (mediaRow.p.trackArtist || mediaRow.p.identity || "") : ""
            }
          }
        }
        Row {
          id: transport
          anchors.right: parent.right
          anchors.rightMargin: Style.space(10)
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(14)
          PlainText {
            anchors.verticalCenter: parent.verticalCenter
            text: "\u{F04AE}"
            font.pixelSize: Style.font.subtitle
            opacity: mediaRow.p && mediaRow.p.canGoPrevious ? 1 : 0.35
            MouseArea { anchors.fill: parent; anchors.margins: -Style.space(6); enabled: !!mediaRow.p && mediaRow.p.canGoPrevious; onClicked: mediaRow.p.previous() }
          }
          Rectangle {
            width: Style.space(38); height: width; radius: width / 2
            color: root.island.textColor
            opacity: mediaRow.p && mediaRow.p.canTogglePlaying ? 1 : 0.35
            PlainText {
              anchors.centerIn: parent
              text: mediaRow.p && mediaRow.p.isPlaying ? "\u{F03E4}" : "\u{F040A}"
              color: "#111111"
              font.pixelSize: Style.font.heading
            }
            MouseArea { anchors.fill: parent; enabled: !!mediaRow.p && mediaRow.p.canTogglePlaying; cursorShape: Qt.PointingHandCursor; onClicked: mediaRow.p.togglePlaying() }
          }
          PlainText {
            anchors.verticalCenter: parent.verticalCenter
            text: "\u{F04AD}"
            font.pixelSize: Style.font.subtitle
            opacity: mediaRow.p && mediaRow.p.canGoNext ? 1 : 0.35
            MouseArea { anchors.fill: parent; anchors.margins: -Style.space(6); enabled: !!mediaRow.p && mediaRow.p.canGoNext; onClicked: mediaRow.p.next() }
          }
        }
      }

      // The timer, with pause / stop right here.
      Rectangle {
        id: timerRow
        readonly property var t: root.island.timerService
        visible: t.active
        width: nowCol.width
        height: Style.space(44)
        radius: Style.space(14)
        color: Qt.rgba(1, 1, 1, 0.06)
        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: root.island.page = "timer"
        }
        PlainText {
          id: timerGlyph
          x: Style.space(14)
          anchors.verticalCenter: parent.verticalCenter
          text: timerRow.t.kind === "stopwatch" ? "\u{F006B}" : "\u{F051F}"
          color: root.island.accent
          font.pixelSize: Style.font.subtitle
        }
        PlainText {
          anchors.left: timerGlyph.right
          anchors.leftMargin: Style.space(10)
          anchors.verticalCenter: parent.verticalCenter
          text: timerRow.t.label + (timerRow.t.running ? "" : "  ·  " + root.island.tr("timer.paused"))
          font.bold: true
          font.features: { "tnum": 1 }
        }
        Row {
          anchors.right: parent.right
          anchors.rightMargin: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(4)
          Chip {
            pad: Style.space(8)
            tint: root.island.textColor
            glyph: timerRow.t.running ? "\u{F03E4}" : "\u{F040A}"
            onClicked: timerRow.t.toggle()
          }
          Chip {
            pad: Style.space(8)
            tint: root.island.bad
            glyph: "\u{F04DB}"
            onClicked: timerRow.t.stop()
          }
        }
      }
    }

    // ------------------------------------------------ what's next
    Row {
      width: parent.width
      spacing: root.gap

      Tile {
        id: eventTile
        width: root.half
        height: Style.space(52)
        readonly property var e: root.cal.next
        hot: !!e && root.cal.nextIn < 15 * 60000
        onActivated: root.island.page = "calendar"
        Rectangle {
          x: Style.space(12)
          anchors.verticalCenter: parent.verticalCenter
          width: Style.space(4); height: Style.space(28); radius: width / 2
          color: eventTile.e ? eventTile.e.color : root.island.subtle
        }
        Column {
          anchors.left: parent.left
          anchors.leftMargin: Style.space(24)
          anchors.right: joinChip.visible ? joinChip.left : parent.right
          anchors.rightMargin: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(2)
          PlainText {
            width: parent.width
            text: eventTile.e ? eventTile.e.title : (root.cal.connected ? root.island.tr("cal.noNext") : root.island.tr("cal.connectShort"))
            font.bold: true
            font.pixelSize: Style.font.bodySmall
          }
          PlainText {
            width: parent.width
            text: eventTile.e ? root.untilText(eventTile.e.start) + "  ·  " + root.fmtTime(eventTile.e.start)
              : root.cal.connected ? root.island.tr("tab.calendar") : root.island.tr("cal.addLink")
            color: root.island.subtle
            font.pixelSize: Style.font.caption
          }
        }
        Chip {
          id: joinChip
          visible: !!eventTile.e && eventTile.e.link !== "" && root.cal.nextIn < 30 * 60000
          anchors.right: parent.right
          anchors.rightMargin: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
          primary: true
          tint: eventTile.e ? eventTile.e.color : root.island.accent
          glyph: "\u{F0567}"
          pad: Style.space(8)
          onClicked: Qt.openUrlExternally(eventTile.e.link)
        }
      }

      Tile {
        id: prayerTile
        width: root.half
        height: Style.space(52)
        readonly property var p: root.today.nextPrayer
        hot: root.today.prayerIn >= 0 && root.today.prayerIn < 15 * 60000
        onActivated: root.island.page = "prayer"
        PlainText {
          x: Style.space(12)
          anchors.verticalCenter: parent.verticalCenter
          text: "\u{F1827}"
          color: root.island.prayerColor
          font.pixelSize: Style.font.heading
        }
        Column {
          anchors.left: parent.left
          anchors.leftMargin: Style.space(40)
          anchors.right: parent.right
          anchors.rightMargin: Style.space(10)
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(2)
          PlainText {
            width: parent.width
            text: prayerTile.p ? prayerTile.p.name + "  " + prayerTile.p.time : root.island.tr("prayer.loading")
            font.bold: true
            font.pixelSize: Style.font.bodySmall
          }
          PlainText {
            width: parent.width
            text: prayerTile.p ? root.untilText(prayerTile.p.at) : ""
            color: root.island.prayerColor
            font.pixelSize: Style.font.caption
          }
        }
      }
    }

    // ------------------------------------------------ quick controls
    // Tap to switch; lit when on.
    Row {
      id: controls
      width: parent.width
      spacing: Style.space(6)
      readonly property var st: root.island.statusService
      readonly property real tileW: (width - spacing * 4) / 5
      Repeater {
        model: [
          { id: "dnd", glyph: "\u{F009B}", label: root.island.tr("ctl.dnd"), on: controls.st.dnd },
          { id: "night", glyph: "\u{F050E}", label: root.island.tr("ctl.night"), on: controls.st.nightLight },
          { id: "awake", glyph: "\u{EF59}", label: root.island.tr("ctl.awake"), on: controls.st.stayAwake },
          { id: "record", glyph: "\u{F044B}", on: root.island.recording,
            label: root.island.tr("ctl.record") },
          { id: "reminder", glyph: "\u{F088C}", on: controls.st.reminders > 0,
            label: controls.st.reminders > 0 ? root.island.trn("ctl.reminders", controls.st.reminders) : root.island.tr("ctl.reminder") }
        ]
        Rectangle {
          width: controls.tileW
          height: Style.space(54)
          radius: Style.space(14)
          color: modelData.on ? Qt.rgba(root.island.accent.r, root.island.accent.g, root.island.accent.b, ctlMouse.containsMouse ? 0.42 : 0.32)
            : ctlMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.1) : Qt.rgba(1, 1, 1, 0.06)
          border.width: 1
          border.color: modelData.on ? Qt.rgba(root.island.accent.r, root.island.accent.g, root.island.accent.b, 0.6) : Qt.rgba(1, 1, 1, 0.04)
          Behavior on color { ColorAnimation { duration: Style.duration(140) } }
          Column {
            anchors.centerIn: parent
            spacing: Style.space(3)
            PlainText {
              anchors.horizontalCenter: parent.horizontalCenter
              text: modelData.glyph
              font.pixelSize: Style.font.heading
              color: modelData.on ? root.island.textColor : root.island.subtle
            }
            PlainText {
              anchors.horizontalCenter: parent.horizontalCenter
              width: Math.min(implicitWidth, controls.tileW - Style.space(8))
              horizontalAlignment: Text.AlignHCenter
              text: modelData.label
              font.pixelSize: Style.font.caption
              font.bold: modelData.on
              color: modelData.on ? root.island.textColor : root.island.subtle
            }
          }
          MouseArea {
            id: ctlMouse
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onClicked: function(e) {
              if (modelData.id === "reminder") {
                if (e.button === Qt.LeftButton && controls.st.reminders > 0) {
                  Quickshell.execDetached(["omarchy-reminder", "show"])
                } else {
                  root.island.collapse()
                  Quickshell.execDetached(["omarchy-reminder", "-i"])
                }
              } else if (modelData.id === "record") {
                // Omarchy's own recorder: stop when it's running, else start it.
                Quickshell.execDetached(modelData.on ? ["omarchy-capture-screenrecording", "--stop-recording"] : ["omarchy-capture-screenrecording"])
              } else {
                controls.st.toggle(modelData.id)
              }
            }
          }
        }
      }
    }

    // Security: passwordless sudo / login or active remote session (red, like the bar showed them).
    Rectangle {
      readonly property var st: root.island.statusService
      visible: st.passwordlessSudo || st.passwordlessLogin
      width: parent.width
      height: visible ? Style.space(34) : 0
      radius: Style.space(12)
      color: Qt.rgba(0.97, 0.44, 0.44, 0.12)
      border.width: 1
      border.color: Qt.rgba(0.97, 0.44, 0.44, 0.35)
      PlainText {
        anchors.left: parent.left
        anchors.leftMargin: Style.space(12)
        anchors.right: turnOffChip.left
        anchors.rightMargin: Style.space(8)
        anchors.verticalCenter: parent.verticalCenter
        text: "\u{F07F5}  " + (parent.st.passwordlessSudo && parent.st.passwordlessLogin ? root.island.tr("ctl.passwordlessBoth")
          : parent.st.passwordlessSudo ? root.island.tr("ctl.passwordlessSudo") : root.island.tr("ctl.passwordlessLogin"))
        color: root.island.bad
        font.pixelSize: Style.font.caption
        font.bold: true
      }
      Chip {
        id: turnOffChip
        anchors.right: parent.right
        anchors.rightMargin: Style.space(6)
        anchors.verticalCenter: parent.verticalCenter
        tint: root.island.bad
        text: root.island.tr("ctl.turnOff")
        onClicked: parent.st.disableSecurity()
      }
    }

    Rectangle {
      readonly property var st: root.island.statusService
      visible: st.remoteSession
      width: parent.width
      height: visible ? Style.space(34) : 0
      radius: Style.space(12)
      color: Qt.rgba(0.97, 0.44, 0.44, 0.12)
      border.width: 1
      border.color: Qt.rgba(0.97, 0.44, 0.44, 0.35)
      PlainText {
        anchors.left: parent.left
        anchors.leftMargin: Style.space(12)
        anchors.verticalCenter: parent.verticalCenter
        text: "\u{F08B9}  " + root.island.tr("ctl.remoteSession")
        color: root.island.bad
        font.pixelSize: Style.font.caption
        font.bold: true
      }
    }

    // ------------------------------------------------ live right now
    Flow {
      width: parent.width
      spacing: Style.space(6)

      // Camera / mic / screen / location in use, and by what
      Repeater {
        model: root.island.privacyService.active
        Pill {
          maxWidth: col.width
          clickable: false
          glyph: Model.PRIVACY[modelData.kind].glyph
          tint: Model.PRIVACY[modelData.kind].color
          text: root.island.tr("privacy.pill").arg(modelData.app).arg(root.island.tr("privacy." + modelData.kind))
        }
      }
      // Headset
      Pill {
        visible: root.island.showHeadset && !!root.island.headset
        maxWidth: col.width
        onActivated: root.island.page = "media"
        readonly property int pct: root.island.headsetBattery
        glyph: "\u{F02CB}"
        tint: pct >= 0 && pct <= root.island.lowBattery ? root.island.bad : pct >= 0 && pct <= 35 ? root.island.warn : root.island.good
        text: root.island.headsetName + (pct >= 0 ? "  " + pct + "%" : "")
      }
      // Server
      Pill {
        // The server in the worst shape (unreachable first), and how many more.
        readonly property var server: {
          var list = root.island.servers, vs = root.island.vpsService
          var best = null, worst = -2
          function rank(h) { return h === -1 ? 3 : h === 2 ? 2 : h === 1 ? 1 : 0 }
          for (var i = 0; i < list.length; i++) {
            var h = vs.health[list[i].host]
            var r = h === undefined ? -1 : rank(h)
            if (r > worst) { worst = r; best = list[i] }
          }
          return best
        }
        readonly property var sample: server ? root.island.vpsService.samples[server.host] : null
        readonly property int h: server && root.island.vpsService.health[server.host] !== undefined ? root.island.vpsService.health[server.host] : 0
        visible: !!server
        maxWidth: col.width
        onActivated: root.island.expand("servers")
        glyph: "\u{F048B}"
        tint: sample ? root.island.healthColor(h) : root.island.subtle
        text: !server ? "" : (sample && sample.ok
          ? server.name + "  " + (root.island.serverReason(server, sample)
              || root.island.tr("home.serverLine").arg(Math.round(sample.cpu)).arg(Math.round(sample.memPercent)).arg(Math.round(sample.diskPercent)))
          : server.name + "  " + (sample ? root.island.tr("vps.unreachable") : root.island.tr("vps.connecting")))
          + (root.island.servers.length > 1 ? "   +" + (root.island.servers.length - 1) : "")
      }
    }

    // ------------------------------------------------ connect banner
    Rectangle {
      visible: root.agents.anyUnconnected
      width: parent.width
      height: visible ? Style.space(46) : 0
      radius: Style.space(14)
      color: Qt.rgba(root.island.accent.r, root.island.accent.g, root.island.accent.b, 0.13)
      PlainText {
        anchors.left: parent.left
        anchors.leftMargin: Style.space(14)
        anchors.right: connectChip.left
        anchors.rightMargin: Style.space(10)
        anchors.verticalCenter: parent.verticalCenter
        text: root.island.tr("home.connectHint")
        font.pixelSize: Style.font.bodySmall
        wrapMode: Text.WordWrap
        maximumLineCount: 2
      }
      Chip {
        id: connectChip
        anchors.right: parent.right
        anchors.rightMargin: Style.space(8)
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
