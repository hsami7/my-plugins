import QtQuick
import qs.Commons
import "../components"

// The island opened because something needs you: an agent asks for
// permission, has a question, or failed; or a server is in trouble.
// A permission request from Claude Code, Codex or OpenCode can be answered
// right here (Deny / Always / Allow, or N / A / Y); its terminal prompt stays
// live, so answering there works too.
Item {
  id: root
  property var island
  property var info: null
  property bool shown: false

  property var last: null
  onInfoChanged: if (info) last = info
  readonly property var d: info || last || ({})
  readonly property bool isServer: d.level === "server"
  readonly property var req: island.alertRequest
  property var lastReq: null
  onReqChanged: if (req) lastReq = req
  readonly property var r: shown ? req : lastReq
  // Color says what it is, not whose it is: amber asks, red failed.
  readonly property color tint: isServer || d.level === "error" ? island.bad : island.warn
  readonly property int pad: Style.space(16)
  readonly property var lines: r && r.detail ? r.detail.split("\n") : []
  readonly property bool isQuestion: !!r && r.kind === "question"

  // Question flow: one question at a time, picks = option indexes per question.
  property int qIndex: 0
  property var picks: []
  property string forId: ""
  property bool editing: reply.activeFocus
  onQIndexChanged: reply.clear()
  function submitText() {
    if (island.sendingReply || !reply.text.trim() || !island.answerable(forId)) return
    var next = picks.slice()
    next[qIndex] = reply.text.trim()
    picks = next
    advance()
  }
  onRChanged: if (r && r.id !== forId) { forId = r.id; qIndex = 0; picks = []; reply.clear(); reply.focus = false }
  readonly property var q: isQuestion && r.questions.length ? r.questions[Math.min(qIndex, r.questions.length - 1)] : null
  readonly property var current: picks[qIndex] || []

  function choose(i) {
    if (island.sendingReply || !island.answerable(forId)) return
    var next = picks.slice()
    var cur = (next[qIndex] || []).slice()
    if (q.multiSelect) {
      var at = cur.indexOf(i)
      if (at >= 0) cur.splice(at, 1); else cur.push(i)
      cur.sort()
      next[qIndex] = cur
      picks = next
    } else {
      next[qIndex] = [i]
      picks = next
      advance()
    }
  }
  function advance() {
    if (!(picks[qIndex] || []).length) return
    if (qIndex < r.questions.length - 1) { qIndex++; return }
    island.answerQuestion(picks, r.id)
  }

  implicitHeight: content.implicitHeight + pad * 2 + Style.space(4)
  height: implicitHeight

  opacity: shown ? 1 : 0
  visible: opacity > 0.01
  Behavior on opacity { NumberAnimation { duration: Style.duration(root.shown ? 200 : 110); easing.type: Easing.OutCubic } }

  MouseArea {
    anchors.fill: parent
    onPressed: function(m) { root.island.cardTouched = true; m.accepted = false }
  }

  Column {
    id: content
    x: root.pad
    y: root.pad + Style.space(4)
    width: root.width - root.pad * 2
    spacing: Style.space(12)

    Chip {
      visible: root.island.pending.length > 0
      text: root.island.tr("alerts.next").arg(root.island.pending.length)
      onClicked: root.island.advanceAlert(true)
    }
    Row {
      width: parent.width
      spacing: Style.space(12)

      Rectangle {
        id: badge
        width: Style.space(40); height: width; radius: width / 2
        color: Qt.rgba(root.tint.r, root.tint.g, root.tint.b, 0.16)
        border.width: 1
        border.color: Qt.rgba(root.tint.r, root.tint.g, root.tint.b, 0.45)

        AgentIcon {
          anchors.centerIn: parent
          visible: !root.isServer
          size: Style.space(22)
          source: root.island.iconUrl(root.d.icon)
          fallback: root.d.name ? root.d.name.charAt(0) : "?"
          color: root.tint
        }
        PlainText {
          anchors.centerIn: parent
          visible: root.isServer
          text: "\u{F048D}"
          color: root.tint
          font.pixelSize: Style.font.heading
        }
      }

      Column {
        width: parent.width - badge.width - parent.spacing
        anchors.verticalCenter: badge.verticalCenter
        spacing: Style.space(3)
        PlainText {
          width: parent.width
          font.bold: true
          font.pixelSize: Style.font.title
          text: root.isQuestion ? root.island.tr("alert.question").arg(root.d.name || "")
            : root.island.bannerTitle(root.d)
        }
        PlainText {
          width: parent.width
          color: root.island.subtle
          font.pixelSize: Style.font.bodySmall
          text: {
            var parts = []
            if (root.d.project) parts.push(root.d.project)
            if (root.d.under) parts.push(root.island.tr("alert.via").arg(root.d.under))
            var h = root.island.hostLabel(root.d.host)
            if (h && !root.d.under) parts.push(h)
            return parts.join("  ·  ")
          }
        }
      }
    }

    // What it wants to do: verb + target, then the command or the diff.
    Rectangle {
      visible: !root.isQuestion && (!!root.r || (root.d.message || "") !== "")
      width: parent.width
      height: visible ? box.implicitHeight + Style.space(20) : 0
      radius: Style.space(12)
      color: Qt.rgba(1, 1, 1, 0.06)
      border.width: 1
      border.color: Qt.rgba(1, 1, 1, 0.07)

      Column {
        id: box
        x: Style.space(12)
        y: Style.space(10)
        width: parent.width - Style.space(24)
        spacing: Style.space(6)

        Row {
          visible: !!root.r
          spacing: Style.space(8)
          width: parent.width
          Rectangle {
            id: verbPill
            height: verbText.implicitHeight + Style.space(4)
            width: verbText.implicitWidth + Style.space(12)
            radius: Style.space(6)
            readonly property color c: root.r && /Run|Write|Edit|Patch/.test(root.r.verb) ? root.island.warn : root.island.accent
            color: Qt.rgba(c.r, c.g, c.b, 0.18)
            PlainText {
              id: verbText
              anchors.centerIn: parent
              text: root.r ? root.r.verb : ""
              color: verbPill.c
              font.pixelSize: Style.font.caption
              font.bold: true
            }
          }
          PlainText {
            width: parent.width - verbPill.width - parent.spacing
            anchors.verticalCenter: verbPill.verticalCenter
            text: root.r ? root.r.target : ""
            font.bold: !!root.r && root.r.verb !== "Run"
            color: root.r && root.r.verb === "Run" ? root.island.subtle : root.island.textColor
            font.family: root.r && root.r.verb === "Run" ? Style.font.family : "monospace"
            font.pixelSize: Style.font.bodySmall
          }
        }

        // Diff / command lines: removed in red, added in green.
        Repeater {
          model: root.r ? root.lines : []
          PlainText {
            width: box.width
            text: modelData
            wrapMode: Text.WrapAnywhere
            maximumLineCount: 4
            font.family: "monospace"
            font.pixelSize: Style.font.caption
            readonly property bool diff: !!root.r && (root.r.verb === "Edit" || root.r.verb === "Patch")
            color: diff && /^\+/.test(modelData) ? root.island.good
              : diff && /^-/.test(modelData) ? root.island.bad
              : Qt.rgba(1, 1, 1, 0.82)
          }
        }

        PlainText {
          visible: !root.r
          width: box.width
          text: root.d.message || ""
          wrapMode: Text.WrapAnywhere
          maximumLineCount: 4
          font.family: "monospace"
          font.pixelSize: Style.font.bodySmall
          color: Qt.rgba(1, 1, 1, 0.85)
        }
      }
    }

    // A question: the options as buttons.
    Column {
      visible: root.isQuestion
      width: parent.width
      PlainText {
        visible: root.island.sendingReply || (!!root.forId && root.island.failedReply === root.forId)
        text: root.island.tr(root.island.sendingReply ? "question.sending" : "question.failed")
        color: root.island.sendingReply ? root.island.subtle : root.island.bad
        font.pixelSize: Style.font.bodySmall
      }
      spacing: Style.space(6)

      Row {
        spacing: Style.space(8)
        width: parent.width
        Rectangle {
          id: qHeader
          visible: !!root.q && root.q.header !== ""
          height: qHeaderText.implicitHeight + Style.space(4)
          width: qHeaderText.implicitWidth + Style.space(12)
          radius: Style.space(6)
          color: Qt.rgba(root.tint.r, root.tint.g, root.tint.b, 0.18)
          PlainText {
            id: qHeaderText
            anchors.centerIn: parent
            text: root.q ? root.q.header : ""
            color: root.tint
            font.pixelSize: Style.font.caption
            font.bold: true
          }
        }
        PlainText {
          visible: root.isQuestion && root.r.questions.length > 1
          anchors.verticalCenter: qHeader.verticalCenter
          text: root.isQuestion ? (root.qIndex + 1) + " / " + root.r.questions.length : ""
          color: root.island.subtle
          font.pixelSize: Style.font.caption
        }
        PlainText {
          visible: !!root.q && !!root.q.multiSelect
          anchors.verticalCenter: qHeader.verticalCenter
          text: root.island.tr("question.pickMany")
          color: root.island.subtle
          font.pixelSize: Style.font.caption
        }
      }

      PlainText {
        width: parent.width
        text: root.q ? root.q.question : ""
        font.bold: true
        font.pixelSize: Style.font.subtitle
        wrapMode: Text.WordWrap
        maximumLineCount: 3
      }

      Repeater {
        model: root.q ? root.q.options : []
        Rectangle {
          id: opt
          readonly property bool picked: root.current.indexOf(index) >= 0
          width: parent.width
          height: optCol.implicitHeight + Style.space(14)
          radius: Style.space(10)
          color: picked ? Qt.rgba(root.tint.r, root.tint.g, root.tint.b, 0.22)
            : optMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.11) : Qt.rgba(1, 1, 1, 0.06)
          border.width: 1
          border.color: picked ? root.tint : Qt.rgba(1, 1, 1, 0.06)
          Behavior on color { ColorAnimation { duration: Style.duration(110) } }

          PlainText {
            id: num
            x: Style.space(10)
            anchors.verticalCenter: parent.verticalCenter
            text: root.q && root.q.multiSelect ? (opt.picked ? "\u{F0132}" : "\u{F0131}") : String(index + 1)
            color: opt.picked ? root.tint : root.island.subtle
            font.pixelSize: Style.font.bodySmall
            font.bold: true
          }
          Column {
            id: optCol
            anchors.left: num.right
            anchors.leftMargin: Style.space(10)
            anchors.right: parent.right
            anchors.rightMargin: Style.space(10)
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(1)
            PlainText {
              width: parent.width
              text: modelData.label
              wrapMode: Text.WordWrap
              maximumLineCount: 2
              font.bold: true
              font.pixelSize: Style.font.bodySmall
            }
            PlainText {
              width: parent.width
              visible: modelData.description !== ""
              text: modelData.description
              color: root.island.subtle
              font.pixelSize: Style.font.caption
              wrapMode: Text.WordWrap
              maximumLineCount: 2
            }
          }
          MouseArea {
            id: optMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.choose(index)
          }
        }
      }

      Rectangle {
        width: parent.width; height: Style.space(36); radius: Style.space(10)
        color: "#1e1e20"
        TextInput {
          id: reply
          readOnly: root.island.sendingReply
          anchors { left: parent.left; leftMargin: Style.space(10); right: submit.left; rightMargin: Style.space(6); verticalCenter: parent.verticalCenter }
          color: root.island.textColor
          clip: true; maximumLength: 500
          font.pixelSize: Style.font.bodySmall
          Keys.onReturnPressed: root.submitText()
          PlainText { text: root.island.tr("question.custom"); visible: !reply.text; color: root.island.subtle; font.pixelSize: Style.font.bodySmall }
        }
        Chip {
          id: submit
          anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
          glyph: "\u{F048A}"
          enabledState: !root.island.sendingReply && !!reply.text.trim()
          onClicked: root.submitText()
        }
      }
      Item {
        width: parent.width
        height: Style.space(32)
        PlainText {
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          color: passMouse.containsMouse ? root.island.textColor : Qt.rgba(1, 1, 1, 0.55)
          font.pixelSize: Style.font.caption
          text: root.d.host === "t3" ? root.island.tr("question.inT3") : root.island.tr("question.inAgent")
          MouseArea {
            id: passMouse
            anchors.fill: parent
            anchors.margins: -Style.space(4)
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.island.passAlert()
          }
        }
        Chip {
          visible: !!root.q && (root.q.multiSelect || root.qIndex > 0)
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          primary: true
          tint: root.tint
          glyph: root.isQuestion && root.qIndex < root.r.questions.length - 1 ? "\u{F0142}" : "\u{F012C}"
          text: root.isQuestion && root.qIndex < root.r.questions.length - 1 ? root.island.tr("question.next") : root.island.tr("question.send")
          enabledState: root.current.length > 0
          onClicked: root.advance()
        }
      }
    }

    PlainText {
      visible: !!root.r && !root.isQuestion && root.r.canAlways && root.r.always !== ""
      width: parent.width
      text: root.r ? root.island.tr("alert.alwaysGrants").arg(root.r.always) : ""
      color: root.island.subtle
      font.pixelSize: Style.font.caption
      wrapMode: Text.WordWrap
      maximumLineCount: 2
    }

    // Answer: Deny · Always · Allow
    Row {
      visible: !!root.r && !root.isQuestion
      width: parent.width
      spacing: Style.space(8)
      readonly property real third: (width - spacing * 2) / 3
      Chip {
        width: root.r && root.r.canAlways ? parent.third : (parent.width - parent.spacing) / 2
        implicitHeight: Style.space(34)
        glyph: "\u{F0156}"
        tint: root.island.bad
        text: root.island.tr("alert.deny")
        onClicked: root.island.answerAlert("deny", root.r ? root.r.id : "x")
      }
      Chip {
        visible: !!root.r && root.r.canAlways
        width: parent.third
        implicitHeight: Style.space(34)
        glyph: "\u{F012D}"
        tint: root.island.textColor
        text: root.island.tr("alert.always")
        onClicked: root.island.answerAlert("always", root.r ? root.r.id : "x")
      }
      Chip {
        width: root.r && root.r.canAlways ? parent.third : (parent.width - parent.spacing) / 2
        implicitHeight: Style.space(34)
        primary: true
        tint: root.island.good
        glyph: "\u{F012C}"
        text: root.island.tr("alert.allow")
        onClicked: root.island.answerAlert("allow", root.r ? root.r.id : "x")
      }
    }

    // Footer: keys, and the way to the agent itself.
    Item {
      width: parent.width
      visible: !root.isQuestion
      height: root.r ? keys.implicitHeight : buttons.height

      PlainText {
        id: keys
        visible: !!root.r
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        color: root.island.subtle
        font.pixelSize: Style.font.caption
        text: !root.island.cardTouched ? root.island.tr("alert.keysArm")
          : root.r && root.r.canAlways ? root.island.tr("alert.keysAlways") : root.island.tr("alert.keys")
      }
      PlainText {
        visible: !!root.r
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        color: termMouse.containsMouse ? root.island.textColor : Qt.rgba(1, 1, 1, 0.55)
        font.pixelSize: Style.font.caption
        text: root.island.tr("alert.openTerminal") + "  \u{F03CC}"
        MouseArea {
          id: termMouse
          anchors.fill: parent
          anchors.margins: -Style.space(4)
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: root.island.passAlert()
        }
      }

      PlainText {
        visible: !root.r
        anchors.left: parent.left
        anchors.right: buttons.left
        anchors.rightMargin: Style.space(10)
        anchors.verticalCenter: parent.verticalCenter
        color: root.island.subtle
        font.pixelSize: Style.font.caption
        text: root.isServer || root.d.level === "error" ? "" : root.island.tr("alert.hint")
      }

      Row {
        id: buttons
        visible: !root.r
        anchors.right: parent.right
        spacing: Style.space(8)
        layoutDirection: Qt.RightToLeft

        Chip {
          primary: true
          tint: root.island.accent
          glyph: root.isServer ? "\u{F048B}" : "\u{F03CC}"
          text: root.isServer ? root.island.tr("alert.openServer") : root.island.tr("alert.goTo")
          implicitHeight: Style.space(32)
          pad: Style.space(14)
          onClicked: root.island.goToAlert()
        }
        Chip {
          glyph: "\u{F0156}"
          tint: root.island.subtle
          text: root.island.tr("alert.dismiss")
          implicitHeight: Style.space(32)
          pad: Style.space(14)
          onClicked: root.island.dismissAlert()
        }
      }
    }
  }
}
