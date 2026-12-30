import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Dated Reminders: a bar button plus a panel to add, review and remove reminders.
// bin/reminders owns the file and the systemd timers; this only runs it and shows the result.
Panel {
  id: root
  moduleName: "tech.hespe.reminders"
  ipcTarget: "tech.hespe.reminders"

  readonly property string backend: decodeURIComponent(Qt.resolvedUrl("bin/reminders").toString().replace(/^file:\/\//, ""))
  readonly property string dataHome: Quickshell.env("XDG_DATA_HOME") || (Quickshell.env("HOME") + "/.local/share")
  readonly property color foreground: bar ? bar.foreground : Commons.Color.foreground
  readonly property color urgent: bar ? bar.urgent : Commons.Color.urgent
  readonly property color dim: Qt.darker(foreground, 1.55)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family

  property var items: []
  property bool watching: false
  property string errorCode: ""
  property real previewEpoch: 0
  property string previewError: ""
  property var removed: null      // last upcoming reminder removed, for Undo
  property bool cursorActive: false
  property int cursorIndex: 0
  readonly property int dueCount: items.filter(function(i) { return i.fired }).length

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  // --- backend ---------------------------------------------------------------

  function apply(text) {
    var doc
    try { doc = JSON.parse(text) } catch (e) { errorCode = "backend"; return false }
    if (doc.error) { errorCode = doc.error; return false }
    items = doc.items
    watching = true
    cursorIndex = Math.max(0, Math.min(cursorIndex, items.length - 1))
    return true
  }

  function refresh() {
    if (stateProc.running) stateProc.again = true
    else stateProc.running = true
  }

  function act(args) {
    if (actionProc.running) return false
    errorCode = ""
    actionProc.command = [backend].concat(args)
    actionProc.running = true
    return true
  }

  function add() {
    if (whatField.text.trim() === "") { errorCode = "title"; whatField.forceActiveFocus(); return }
    if (whenField.text.trim() === "") { errorCode = "when"; whenField.forceActiveFocus(); return }
    // "--when=x" and "--" keep text that starts with a dash from being read as an option
    act(["add", "--json", "--when=" + whenField.text, "--link=" + linkField.text, "--", whatField.text])
  }

  function remove(item) {
    if (item && act(["remove", "--json", item.id])) removed = item.fired ? null : item
  }

  function undo() {
    var i = removed
    if (i && act(["add", "--json", "--when=" + i.at, "--body=" + i.body, "--link=" + i.link, "--", i.title])) removed = null
  }

  function openLink(item) {
    if (!item || !item.link) return
    Quickshell.execDetached(["xdg-open", item.link])
    close()
  }

  function when(epoch) {
    var d = new Date(epoch * 1000)
    var locale = Qt.locale(Commons.I18n.formatLocale)
    var sameYear = d.getFullYear() === new Date().getFullYear()
    return d.toLocaleDateString(locale, sameYear ? "ddd d MMM" : "ddd d MMM yyyy") + ", " + d.toLocaleTimeString(locale, Locale.ShortFormat)
  }

  function moveCursor(dy) {
    pointerGate.reset()
    if (dy < 0 && cursorActive && cursorIndex === 0) { cursorActive = false; whatField.forceActiveFocus(); return }
    if (!cursorActive) cursorActive = true
    else cursorIndex = Math.max(0, Math.min(items.length - 1, cursorIndex + dy))
    list.positionViewAtIndex(cursorIndex, ListView.Contain)
  }

  function toList() {
    if (items.length === 0) return
    keyCatcher.forceActiveFocus()
    cursorActive = true
  }

  onOpenedChanged: {
    if (!opened) return
    errorCode = ""
    removed = null
    cursorActive = false
    cursorIndex = 0
    refresh()
  }
  Component.onCompleted: refresh()

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  PointerMoveGate { id: pointerGate; referenceItem: list }

  Process {
    id: stateProc
    property bool again: false
    command: [root.backend, "state"]
    stdout: StdioCollector { onStreamFinished: root.apply(text) }
    onExited: if (again) { again = false; Qt.callLater(root.refresh) }
  }

  Process {
    id: actionProc
    stdout: StdioCollector {
      onStreamFinished: {
        if (!root.apply(text)) { root.removed = null; return }
        if (actionProc.command[1] === "add" && actionProc.command[3] === "--when=" + whenField.text) {
          whatField.text = ""; whenField.text = ""; linkField.text = ""
        }
      }
    }
  }

  // Shows how the typed date was understood before it is added.
  Process {
    id: parseProc
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          var doc = JSON.parse(text)
          root.previewEpoch = doc.epoch || 0
          root.previewError = doc.error || ""
        } catch (e) { }
      }
    }
    onExited: if (command[2] !== whenField.text) parseDelay.restart()
  }
  Timer {
    id: parseDelay
    interval: 250
    onTriggered: {
      if (whenField.text.trim() === "" || parseProc.running) return
      parseProc.command = [root.backend, "parse", whenField.text]
      parseProc.running = true
    }
  }

  // Changes made elsewhere: a reminder coming due, or one added from the terminal.
  // Only watched after the first "state", which creates the file: a missing file can't be watched.
  FileView {
    path: root.watching ? root.dataHome + "/dated-reminders/reminders.json" : ""
    watchChanges: true
    printErrors: false
    onFileChanged: { reload(); root.refresh() }
  }

  // --- bar button ------------------------------------------------------------

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "󰃰"
    tooltipText: root.dueCount > 0
      ? strings.tn("due", root.dueCount).arg(Commons.I18n.formatNumber(root.dueCount))
      : root.items.length > 0
        ? strings.tn("upcoming", root.items.length).arg(Commons.I18n.formatNumber(root.items.length))
        : strings.t("title")
    onPressed: function(mouseButton) { root.toggle() }
  }

  Rectangle {
    visible: root.dueCount > 0
    anchors.top: button.top
    anchors.right: button.right
    z: 10
    implicitWidth: Math.max(Style.space(14), badge.implicitWidth + Style.space(6))
    implicitHeight: Style.space(14)
    radius: height / 2
    color: Commons.Color.accent
    border.width: 1
    border.color: root.bar ? root.bar.background : "transparent"

    Label {
      id: badge
      anchors.centerIn: parent
      text: root.dueCount > 9 ? "9+" : String(root.dueCount)
      color: "white"
      font.pixelSize: Style.font.caption * 0.85
      font.bold: true
    }
  }

  // --- panel -----------------------------------------------------------------

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: whatField
    contentWidth: panel.fittedContentWidth(Style.space(460))
    contentHeight: panel.fittedContentHeight(Style.space(420), Style.space(420))

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      blocked: whatField.activeFocus || whenField.activeFocus || linkField.activeFocus
      onMoveRequested: function(dx, dy) { if (dy !== 0) root.moveCursor(dy) }
      onActivateRequested: if (root.cursorActive) root.openLink(root.items[root.cursorIndex])
      onDeleteRequested: if (root.cursorActive) root.remove(root.items[root.cursorIndex])
      onCloseRequested: root.close()
      onTabRequested: { root.cursorActive = false; whatField.forceActiveFocus() }
      onTextKey: function(t) {
        if (t === "/") { root.cursorActive = false; whatField.forceActiveFocus() }
        else if (t === "u") root.undo()
      }

      ColumnLayout {
        anchors.fill: parent
        spacing: Style.space(8)

        Label {
          text: strings.t("title")
          font.pixelSize: Style.font.title
          font.bold: true
        }

        Field {
          id: whatField
          placeholderText: strings.t("what.placeholder")
          maximumLength: 200
          KeyNavigation.tab: whenField
        }
        Field {
          id: whenField
          placeholderText: strings.t("when.placeholder")
          maximumLength: 80
          onTextChanged: { root.previewEpoch = 0; root.previewError = ""; parseDelay.restart() }
          KeyNavigation.tab: linkField
        }
        RowLayout {
          Layout.fillWidth: true
          spacing: Style.space(6)
          Field {
            id: linkField
            placeholderText: strings.t("link.placeholder")
            maximumLength: 2000
            Keys.onTabPressed: root.items.length > 0 ? root.toList() : whatField.forceActiveFocus()
          }
          PanelButton {
            text: strings.t("add")
            bordered: true
            onClicked: root.add()
          }
        }

        RowLayout {
          Layout.fillWidth: true
          spacing: Style.space(8)
          Label {
            Layout.fillWidth: true
            readonly property string problem: root.errorCode || (whenField.text !== "" ? root.previewError : "")
            text: problem !== "" ? strings.t("error." + problem)
              : root.previewEpoch > 0 ? root.when(root.previewEpoch)
              : root.removed ? strings.t("removed").arg(root.removed.title)
              : strings.t("hint.when")
            color: problem !== "" ? root.urgent : root.previewEpoch > 0 ? Commons.Color.accent : root.dim
            font.pixelSize: Style.font.caption
          }
          SmallButton {
            visible: !!root.removed
            text: strings.t("undo")
            iconText: "󰕌"
            onClicked: root.undo()
          }
        }

        PanelSeparator { Layout.fillWidth: true }

        Item {
          Layout.fillWidth: true
          Layout.fillHeight: true

          Label {
            anchors.centerIn: parent
            visible: root.items.length === 0
            text: strings.t("empty")
            color: root.dim
          }
          ListView {
            id: list
            anchors.fill: parent
            clip: true
            spacing: Style.space(4)
            boundsBehavior: Flickable.StopAtBounds
            model: root.items
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
            delegate: Row {
              required property var modelData
              required property int index
              width: list.width
              EntryRow { width: parent.width; entry: parent.modelData; rowIndex: parent.index }
            }
          }
        }

        Label {
          visible: root.cursorActive && root.items.length > 0
          Layout.fillWidth: true
          text: strings.t("hint")
          color: root.dim
          font.pixelSize: Style.font.caption
        }
      }
    }
  }

  // --- parts -----------------------------------------------------------------

  component Label: Text {
    textFormat: Text.PlainText
    color: root.foreground
    font.family: root.fontFamily
    font.pixelSize: Style.font.body
    elide: Text.ElideRight
  }

  component Field: TextField {
    Layout.fillWidth: true
    foreground: root.foreground
    onTextEdited: root.errorCode = ""
    Keys.onReturnPressed: root.add()
    Keys.onEnterPressed: root.add()
    Keys.onEscapePressed: { if (text !== "") text = ""; else root.close() }
    Keys.onDownPressed: root.toList()
  }

  component PanelButton: Button {
    foreground: root.foreground
    fontFamily: root.fontFamily
  }

  component SmallButton: PanelButton {
    fontSize: Style.font.caption
    verticalPadding: Style.space(2)
  }

  component EntryRow: CursorSurface {
    id: row
    property var entry: null
    property int rowIndex: 0
    readonly property bool due: !!entry && entry.fired

    hasCursor: root.cursorActive && root.cursorIndex === rowIndex
    foreground: root.foreground
    height: Style.space(52)

    MouseArea {
      id: hover
      anchors.fill: parent
      hoverEnabled: true
      onPositionChanged: function(mouse) {
        if (!pointerGate.moved(hover, mouse)) return
        root.cursorActive = true
        root.cursorIndex = row.rowIndex
      }
    }

    RowLayout {
      anchors.fill: parent
      anchors.margins: Style.space(4)
      anchors.leftMargin: Style.space(8)
      anchors.rightMargin: Style.space(10)
      spacing: Style.space(6)

      ColumnLayout {
        Layout.fillWidth: true
        spacing: Style.space(1)
        Label {
          Layout.fillWidth: true
          text: row.entry ? row.entry.title : ""
          font.bold: true
        }
        Label {
          Layout.fillWidth: true
          text: !row.entry ? ""
            : !row.entry.armed ? strings.t("row.unscheduled")
            : (row.due ? strings.t("row.due").arg(root.when(row.entry.epoch)) : root.when(row.entry.epoch))
              + (row.entry.body ? "  ·  " + row.entry.body : "")
          color: row.entry && !row.entry.armed ? root.urgent : row.due ? Commons.Color.accent : root.dim
          font.pixelSize: Style.font.caption
        }
      }
      SmallButton {
        visible: !!row.entry && row.entry.link !== ""
        text: strings.t("open")
        iconText: "󰌹"
        onClicked: root.openLink(row.entry)
      }
      SmallButton {
        text: strings.t(row.due ? "done" : "remove")
        iconText: row.due ? "󰄬" : "󰅖"
        onClicked: root.remove(row.entry)
      }
    }
  }
}
