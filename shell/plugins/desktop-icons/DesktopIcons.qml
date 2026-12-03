import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import "DesktopIconsModel.js" as DesktopIconsModel

// App icons on the desktop, for the apps shell.json lists under desktop.icons
// (omarchy desktop add <app>). They sit over the background and under every
// window, down the left edge below the bar, and a click on one launches its
// app. None are listed by default, and with none listed there is no surface.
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

  FontMetrics {
    id: labelMetrics
    font.family: Style.font.menuFamily
    font.pixelSize: Style.font.caption
  }

  Variants {
    model: root.entries.length > 0 ? Quickshell.screens : []

    PanelWindow {
      id: panel

      required property var modelData

      readonly property int rows: DesktopIconsModel.rowsThatFit(panel.height - root.margin * 2, root.cellHeight, root.spacing)
      readonly property int columns: DesktopIconsModel.columnsFor(root.entries.length, rows)

      screen: modelData
      anchors { top: true; bottom: true; left: true }
      implicitWidth: Math.max(1, root.margin * 2 + columns * root.cellWidth + Math.max(0, columns - 1) * root.spacing)
      color: "transparent"

      // Below the bar rather than under it, and taking no room from windows.
      exclusionMode: ExclusionMode.Normal
      exclusiveZone: 0
      WlrLayershell.namespace: "omarchy-desktop-icons"
      WlrLayershell.layer: WlrLayer.Bottom
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

      // Clicks beside the icons reach the background beneath.
      mask: Region { item: iconArea }

      Item {
        id: iconArea
        x: root.margin
        y: root.margin
        width: panel.columns * root.cellWidth + Math.max(0, panel.columns - 1) * root.spacing
        height: Math.min(root.entries.length, panel.rows) * (root.cellHeight + root.spacing)

        Repeater {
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
              visible: pointer.containsMouse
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
              acceptedButtons: Qt.LeftButton
              onClicked: {
                if (root.appLibrary) root.appLibrary.launch(cell.modelData.id, root.appLibrary.entryName(cell.modelData))
              }
            }
          }
        }
      }
    }
  }
}
