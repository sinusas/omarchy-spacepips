import QtQuick
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// The settings, as a card under the bar. Labels, defaults and limits come from manifest.json, so
// they are written once; a change is saved to the widget's entry in shell.json right away. What
// needs typing (your own counts, hidden workspaces) is for the file: see the README.
// A KeyboardPanel and not a PopupCard, which gets no keys (Esc) until the pointer has been on it.
KeyboardPanel {
  id: card

  // The widget: setting(name, fallback) and saveSettings({name: value}).
  required property var widget

  property bool drawing: false  // the list of apps to draw an icon for is unfolded
  onOpenChanged: if (!open) drawing = false

  property var options: ({})  // key -> its entry in the manifest's schema

  // `when`: the setting that has to be on for this one to matter; the row is dimmed without it.
  readonly property var sections: [
    { title: "Pips", rows: [{ key: "appStatus" }, { key: "claudeStatus" }, { key: "herdrStatus" },
      { key: "busyStatus", when: "appStatus" }, { key: "unsavedStatus" }] },
    { title: "Unread counts", rows: [{ count: "hey", label: "HEY" }, { count: "github", label: "GitHub (uses gh)" },
      { count: "fizzy", label: "Fizzy (uses fizzy)" }] },
    { title: "Icons", rows: [{ key: "showIcons" }, { key: "groupIcons", when: "showIcons" }, { key: "maxIcons", when: "showIcons" }] },
    { title: "Workspaces", rows: [{ key: "showScratchpad" }, { key: "perMonitor" }, { key: "showEmpty" },
      { key: "maxWorkspaceId", when: "showEmpty" }] },
    { title: "Several monitors", rows: [{ key: "omarchyMonitorBlocks" }, { key: "localWorkspaceNumbers" },
      { key: "workspacesPerMonitor", when: "localWorkspaceNumbers" }] }
  ]

  function value(key) {
    var option = card.options[key]
    return card.widget.setting(key, option ? option.defaultValue : undefined)
  }
  function save(key, value) {
    var change = {}
    change[key] = value
    card.widget.saveSettings(change)
  }
  function toggleCount(name) {
    var names = card.widget.countApps.slice()
    var at = names.indexOf(name)
    if (at === -1) names.push(name)
    else names.splice(at, 1)
    card.save("countApps", names)
  }

  padding: Style.space(12)
  contentWidth: card.fittedContentWidth(Style.space(360))
  contentHeight: card.fittedContentHeight(header.height + column.implicitHeight, Style.space(820))

  property LimitedFile manifest: LimitedFile {
    path: decodeURIComponent(String(Qt.resolvedUrl("../manifest.json")).replace(/^file:\/\//, ""))
    onComplete: function(text) {
      var found = {}
      JSON.parse(text).barWidget.schema.forEach(function(option) { found[option.key] = option })
      card.options = found
    }
  }

  focusTarget: keys
  Item {
    id: keys
    Keys.onEscapePressed: card.open = false
  }

  Item {
    id: header
    width: parent.width
    height: Style.space(32)
    Text {
      anchors.left: parent.left
      anchors.leftMargin: Style.spacing.controlPaddingX
      anchors.verticalCenter: parent.verticalCenter
      text: "Spacepips settings"
      color: Commons.Color.popups.text
      font.family: Style.font.family
      font.pixelSize: Style.font.subtitle
      font.bold: true
    }
    StepButton {
      anchors.right: parent.right
      anchors.rightMargin: Style.spacing.controlPaddingX
      anchors.verticalCenter: parent.verticalCenter
      text: "×"
      onPressed: card.open = false
    }
  }

  Flickable {
    id: view
    anchors.fill: parent
    anchors.topMargin: header.height
    contentHeight: column.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    Column {
      id: column
      width: parent.width

      Repeater {
        model: card.sections

        Column {
          id: section
          required property var modelData
          required property int index
          width: column.width

          PanelSectionHeader {
            text: section.modelData.title
            foreground: Commons.Color.popups.text
            leftPadding: Style.spacing.controlPaddingX
            topPadding: section.index === 0 ? Style.space(4) : Style.space(12)
            bottomPadding: Style.space(3)
          }

          Repeater {
            model: section.modelData.rows

            Rectangle {
              id: row
              required property var modelData
              readonly property var option: card.options[modelData.key] || ({})
              readonly property bool number: option.type === "integer"
              readonly property bool relevant: !modelData.when || card.value(modelData.when) === true
              readonly property bool on: modelData.count ? card.widget.countApps.indexOf(modelData.count) !== -1
                : card.value(modelData.key) === true

              function step(by) {
                var next = Math.max(row.option.min, Math.min(row.option.max, Number(card.value(row.modelData.key)) + by))
                card.save(row.modelData.key, next)
              }

              width: section.width
              height: Style.spacing.popupRowHeight
              radius: Style.cornerRadius
              color: mouse.containsMouse ? Style.hoverFill : "transparent"
              opacity: row.relevant ? 1 : 0.45

              Text {
                anchors.left: parent.left
                anchors.leftMargin: Style.spacing.controlPaddingX
                anchors.right: control.left
                anchors.rightMargin: Style.space(8)
                anchors.verticalCenter: parent.verticalCenter
                text: row.modelData.label || row.option.label || ""
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: Commons.Color.popups.text
                font.family: Style.font.family
                font.pixelSize: Style.font.body
              }

              MouseArea {
                id: mouse
                anchors.fill: parent
                hoverEnabled: true
                enabled: !row.number
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  if (row.modelData.count) card.toggleCount(row.modelData.count)
                  else card.save(row.modelData.key, !row.on)
                }
              }

              Loader {
                id: control
                anchors.right: parent.right
                anchors.rightMargin: Style.spacing.controlPaddingX
                anchors.verticalCenter: parent.verticalCenter
                sourceComponent: row.number ? stepper : onOff
              }

              Component {
                id: onOff
                ToggleSwitch {
                  interactive: false  // the row takes the click
                  trackHeight: 16
                  checked: row.on
                  foreground: Commons.Color.popups.text
                }
              }

              Component {
                id: stepper
                Row {
                  spacing: Style.space(2)
                  StepButton { text: "−"; onPressed: row.step(-1) }
                  Text {
                    width: Style.space(28)
                    height: Style.space(22)
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: row.modelData.key === "maxIcons" && Number(card.value("maxIcons")) === 0 ? "all" : String(card.value(row.modelData.key))
                    color: Commons.Color.popups.text
                    font.family: Style.font.family
                    font.pixelSize: Style.font.body
                  }
                  StepButton { text: "+"; onPressed: row.step(1) }
                }
              }
            }
          }
        }
      }

      PanelSectionHeader {
        text: "More"
        foreground: Commons.Color.popups.text
        leftPadding: Style.spacing.controlPaddingX
        topPadding: Style.space(12)
        bottomPadding: Style.space(3)
      }
      PopupMenuRow {
        id: drawRow
        text: card.drawing ? "Draw an icon for which app?" : "Draw an app's icon…"
        onTriggered: {
          card.drawing = !card.drawing
          // The list opens below the card's edge: bring it up once it is laid out.
          if (card.drawing) Qt.callLater(function() {
            column.forceLayout()
            view.contentY = Math.max(0, Math.min(drawRow.y, column.implicitHeight - view.height))
          })
        }
      }
      Repeater {
        model: card.drawing ? card.widget.openApps() : []

        Item {
          id: app
          required property var modelData
          width: column.width
          height: appRow.height

          PopupMenuRow {
            id: appRow
            x: Style.space(18)
            width: app.width - x - (standard.visible ? standard.width : 0)
            clip: true
            text: app.modelData.name + (app.modelData.generic ? " · generic" : "")
            onTriggered: { card.open = false; card.widget.drawIcon(app.modelData.cls) }
          }
          // Only an app with a drawn icon can go back to the standard one.
          PopupMenuRow {
            id: standard
            visible: app.modelData.drawn
            anchors.right: parent.right
            width: contentWidth
            text: "Use standard"
            onTriggered: card.widget.undrawIcon(app.modelData.cls)
          }
        }
      }
      PopupMenuRow {
        text: "Edit the settings file…"
        onTriggered: { card.open = false; card.widget.editSettingsFile() }
      }
      PopupMenuRow {
        text: "Open the icons folder…"
        onTriggered: { card.open = false; card.widget.openIconsFolder() }
      }
    }
  }

  component StepButton: Rectangle {
    id: button
    property alias text: sign.text
    signal pressed()
    width: Style.space(22)
    height: Style.space(22)
    radius: Style.cornerRadius
    color: buttonMouse.containsMouse ? Style.hoverFill : "transparent"
    Text {
      id: sign
      anchors.centerIn: parent
      color: Commons.Color.popups.text
      font.family: Style.font.family
      font.pixelSize: Style.font.body
    }
    MouseArea {
      id: buttonMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: button.pressed()
    }
  }
}
