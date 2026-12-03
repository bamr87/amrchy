// Desktop icons: which apps shell.json puts on the desktop, and where each one
// sits. Plain functions, so the tests can run them under Node.

// The desktop ids listed under desktop.icons, in order: each once, without a
// .desktop suffix, and nothing that is not a name.
function iconIds(config) {
  var desktop = config && typeof config.desktop === "object" && !Array.isArray(config.desktop) ? config.desktop : null
  var listed = desktop && Array.isArray(desktop.icons) ? desktop.icons : []
  var seen = {}
  var ids = []
  for (var i = 0; i < listed.length; i++) {
    if (typeof listed[i] !== "string") continue
    var id = listed[i].trim().replace(/\.desktop$/, "")
    if (!id || seen[id]) continue
    seen[id] = true
    ids.push(id)
  }
  return ids
}

// How many icons fit down the screen: at least one, so a short screen still
// shows every icon, in more columns.
function rowsThatFit(height, cellHeight, spacing) {
  if (!(cellHeight > 0)) return 1
  return Math.max(1, Math.floor((height + spacing) / (cellHeight + spacing)))
}

// Icons fill the first column from the top, then the next one, as desktops do.
function cellAt(index, rows) {
  var perColumn = Math.max(1, rows)
  return { column: Math.floor(index / perColumn), row: index % perColumn }
}

function columnsFor(count, rows) {
  return count > 0 ? Math.ceil(count / Math.max(1, rows)) : 0
}

if (typeof module !== "undefined") module.exports = { iconIds: iconIds, rowsThatFit: rowsThatFit, cellAt: cellAt, columnsFor: columnsFor }
