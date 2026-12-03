import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "DesktopIconsModel.js" as DesktopIconsModel

// App icons on the desktop, for the apps shell.json lists under desktop.icons
// (omarchy desktop add <app>). They sit over the background and under every
// window, down the left edge below the bar. A click on one launches its app;
// a right-click offers to open it or take it off the desktop, as the dock's
// menu does for the dock. None are listed by default, and with none listed
// there is no surface.
Item {
  id: root

  property var shell: null
  property var manifest: null

  readonly property var appLibrary: shell ? shell.appLibrary : null
  readonly property var ids: DesktopIconsModel.iconIds(shell ? shell.shellConfig : null)

  // An app that is not installed has nothing to launch, so its icon waits
  // until it is.
  readonly property var entries: {
    var appsRevision = DesktopEntries.applications.values.length
    var out = []
    for (var i = 0; i < root.ids.length; i++) {
      var entry = DesktopEntries.byId(root.ids[i])
      if (entry) out.push(entry)
    }
    return out
  }

  readonly property int iconSize: Math.round(48 * Style.fontScale)
  readonly property int cellWidth: Math.round(96 * Style.fontScale)
  readonly property int cellPadding: Style.spacing.sm
  readonly property int labelGap: Style.spacing.xs
  readonly property int labelHeight: Math.ceil(labelMetrics.height * 2)
  readonly property int cellHeight: cellPadding * 2 + iconSize + labelGap + labelHeight + Style.spacing.xs * 2
  readonly property int spacing: Style.spacing.sm
  readonly property int margin: Style.spacing.lg

  // The icon whose menu is open, and the screen it is on; none while closed.
  property var menuEntry: null
  property var menuScreen: null
  property var menuCell: null

  function openMenu(entry, screen, cell) {
    root.menuEntry = entry
    root.menuScreen = screen
    root.menuCell = cell
  }

  function closeMenu() {
    root.menuEntry = null
    root.menuScreen = null
    root.menuCell = null
  }

  function launch(entry) {
    if (root.appLibrary && entry) root.appLibrary.launch(entry.id, root.appLibrary.entryName(entry))
  }

  // Through the command, so the list is saved where omarchy desktop keeps it
  // and the shell reloads it like any other change.
  function removeFromDesktop(entry) {
    if (entry) Util.execDetached("omarchy-desktop remove " + Util.shellQuote(String(entry.id)))
  }

  FontMetrics {
    id: labelMetrics
    font.family: Style.font.menuFamily
    font.pixelSize: Style.font.caption
  }

  // Where each icon is on the first screen, in its window's coordinates, for
  // test/ui-audit to click, as the bar's debugBarGeometry is for its widgets.
  ShellIpc {
    target: "omarchy.desktop-icons"

    function debugGeometry(): string {
      var windows = iconWindows.instances
      return JSON.stringify(windows.length > 0 ? windows[0].debugGeometry() : [])
    }
  }

  Variants {
    id: iconWindows
    model: root.entries.length > 0 ? Quickshell.screens : []

    PanelWindow {
      id: panel

      required property var modelData

      readonly property int rows: DesktopIconsModel.rowsThatFit(panel.height - root.margin * 2, root.cellHeight, root.spacing)
      readonly property int columns: DesktopIconsModel.columnsFor(root.entries.length, rows)
      readonly property int iconsWidth: columns * root.cellWidth + Math.max(0, columns - 1) * root.spacing
      readonly property bool menuHere: root.menuEntry !== null && root.menuScreen === panel.screen

      function debugGeometry() {
        var out = []
        for (var i = 0; i < icons.count; i++) {
          var cell = icons.itemAt(i)
          if (!cell) continue
          var point = cell.mapToItem(null, 0, 0)
          out.push({ id: String(cell.modelData.id), x: Math.round(point.x), y: Math.round(point.y), width: Math.round(cell.width), height: Math.round(cell.height) })
        }
        return out
      }

      screen: modelData
      anchors { top: true; bottom: true; left: true }
      // Room for the menu beside the icons while it is open.
      implicitWidth: Math.max(1, root.margin * 2 + iconsWidth + (menuHere ? root.spacing + menu.width : 0))
      color: "transparent"

      // Below the bar rather than under it, and taking no room from windows.
      exclusionMode: ExclusionMode.Normal
      exclusiveZone: 0
      WlrLayershell.namespace: "omarchy-desktop-icons"
      WlrLayershell.layer: WlrLayer.Bottom
      // The keyboard when clicked, so the right-click that opens the menu also
      // hands it Escape. Kept constant: switching it as the menu opens stops
      // the surface getting the pointer's button presses.
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

      // A click anywhere else closes the menu, as the dock's does.
      HyprlandFocusGrab {
        active: panel.menuHere
        windows: [panel]
        onCleared: root.closeMenu()
      }

      // Clicks beside the icons and the menu reach the background beneath.
      mask: Region {
        item: iconArea
        Region { item: panel.menuHere ? menu : null }
      }


      Item {
        id: iconArea
        x: root.margin
        y: root.margin
        width: panel.iconsWidth
        height: Math.min(root.entries.length, panel.rows) * (root.cellHeight + root.spacing)
        focus: panel.menuHere
        Keys.onEscapePressed: root.closeMenu()

        Repeater {
          id: icons
          model: root.entries

          delegate: Item {
            id: cell

            required property int index
            required property var modelData
            readonly property var place: DesktopIconsModel.cellAt(index, panel.rows)

            x: place.column * (root.cellWidth + root.spacing)
            y: place.row * (root.cellHeight + root.spacing)
            width: root.cellWidth
            height: root.cellHeight

            Rectangle {
              anchors.fill: parent
              radius: Style.cornerRadius
              color: Util.alpha(Commons.Color.background, 0.55)
              visible: pointer.containsMouse || root.menuCell === cell
            }

            Image {
              id: icon
              anchors.horizontalCenter: parent.horizontalCenter
              y: root.cellPadding
              width: root.iconSize
              height: root.iconSize
              sourceSize: Qt.size(root.iconSize * 2, root.iconSize * 2)
              source: root.appLibrary ? root.appLibrary.iconSource(cell.modelData.icon) : ""
              fillMode: Image.PreserveAspectFit
              smooth: true
              mipmap: true
            }

            // The name stands on a backing of the theme's own background, so
            // it reads on any wallpaper.
            Rectangle {
              anchors.centerIn: label
              width: Math.min(cell.width, label.contentWidth + Style.spacing.sm * 2)
              height: label.contentHeight + Style.spacing.xs * 2
              radius: Style.cornerRadius
              color: Util.alpha(Commons.Color.background, 0.75)
            }

            Text {
              id: label
              anchors.top: icon.bottom
              anchors.topMargin: root.labelGap + Style.spacing.xs
              anchors.horizontalCenter: parent.horizontalCenter
              width: parent.width - Style.spacing.sm * 2
              textFormat: Text.PlainText
              text: root.appLibrary ? root.appLibrary.entryName(cell.modelData) : ""
              color: Commons.Color.foreground
              font: labelMetrics.font
              horizontalAlignment: Text.AlignHCenter
              wrapMode: Text.Wrap
              maximumLineCount: 2
              elide: Text.ElideRight
            }

            MouseArea {
              id: pointer
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              acceptedButtons: Qt.LeftButton | Qt.RightButton
              onClicked: function(mouse) {
                if (mouse.button === Qt.RightButton) {
                  root.openMenu(cell.modelData, panel.screen, cell)
                } else {
                  root.closeMenu()
                  root.launch(cell.modelData)
                }
              }
            }
          }
        }
      }

      BorderSurface {
        id: menu

        visible: panel.menuHere
        width: Math.max(Style.space(140), openRow.contentWidth, removeRow.contentWidth) + padding * 2
        height: menuColumn.implicitHeight + padding * 2
        // Beside the icon it belongs to, level with its top, kept on screen.
        x: iconArea.x + panel.iconsWidth + root.spacing
        y: root.menuCell ? Math.min(iconArea.y + root.menuCell.y, panel.height - height - root.margin) : 0
        radius: Style.cornerRadius
        color: Commons.Color.popups.background
        borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Style.normalBorderWidth)
        padding: Style.spacing.sm

        Column {
          id: menuColumn
          x: menu.contentLeftInset
          y: menu.contentTopInset
          width: menu.width - menu.contentLeftInset - menu.contentRightInset

          PopupMenuRow {
            id: openRow
            width: parent.width
            text: Commons.I18n.t("desktopIcons.open")
            onTriggered: {
              var entry = root.menuEntry
              root.closeMenu()
              root.launch(entry)
            }
          }

          PopupMenuRow {
            id: removeRow
            width: parent.width
            text: Commons.I18n.t("desktopIcons.removeFromDesktop")
            onTriggered: {
              var entry = root.menuEntry
              root.closeMenu()
              root.removeFromDesktop(entry)
            }
          }
        }
      }
    }
  }
}
