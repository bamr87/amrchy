#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

export OMARCHY_PATH="$ROOT"

TMPDIR=$(mktemp -d)
trap 'rm -rf "$TMPDIR"' EXIT

ROOT="$ROOT" run_node_test <<'JS'
const model = requireFromRoot('shell/plugins/desktop-icons/DesktopIconsModel.js')

assertDeepEqual(model.iconIds({ desktop: { icons: ['folio', 'folio.desktop', ' btop ', 7, '', 'btop'] } }), ['folio', 'btop'],
  'desktop icons are listed once each, without the .desktop suffix or anything that is not a name')
assertDeepEqual(model.iconIds({ desktop: 'folio' }), [], 'a desktop that is not an object lists no icons')
assertDeepEqual(model.iconIds(null), [], 'no shell config lists no icons')

const rows = model.rowsThatFit(300, 100, 10)
assertEqual(rows, 2, 'as many icons fit down the screen as their cells and gaps allow')
assertEqual(model.rowsThatFit(40, 100, 10), 1, 'a screen too short for one cell still takes one icon per column')
assertDeepEqual([0, 1, 2].map(i => model.cellAt(i, rows)), [{ column: 0, row: 0 }, { column: 0, row: 1 }, { column: 1, row: 0 }],
  'icons fill the first column before the next')
assertEqual(model.columnsFor(3, rows), 2, 'three icons in rows of two take two columns')
JS

home="$TMPDIR/home"
apps="$home/.local/share/applications"
mkdir -p "$home/.config/omarchy" "$apps"
touch "$apps/folio.desktop" "$apps/btop.desktop" "$apps/obsidian.desktop"
mock_bin="$TMPDIR/bin"
mkdir -p "$mock_bin"
printf '#!/bin/bash\nexit 0\n' >"$mock_bin/omarchy-shell"
chmod +x "$mock_bin/omarchy-shell"
desktop() { HOME="$home" XDG_DATA_DIRS="$TMPDIR/none" OMARCHY_PATH="$ROOT" PATH="$mock_bin:$ROOT/bin:$PATH" omarchy-desktop "$@"; }
icons() { desktop icons | paste -sd ' ' -; }

[[ -z $(icons) ]] || fail "the desktop has no icons until some are added" "$(icons)"
desktop add folio btop.desktop >/dev/null
desktop add btop obsidian >/dev/null
[[ $(icons) == "folio btop obsidian" ]] || fail "added icons go after the others, each once" "$(icons)"
jq -e '.version == 1' "$home/.config/omarchy/shell.json" >/dev/null || fail "the saved shell.json stays version 1"
if desktop add nonesuch 2>/dev/null; then
  fail "an app that is not installed is refused"
fi
[[ $(icons) == "folio btop obsidian" ]] || fail "a refused add changes nothing" "$(icons)"
pass "omarchy desktop add puts installed apps on the desktop, in order, once each"

desktop remove btop >/dev/null
[[ $(icons) == "folio obsidian" ]] || fail "a removed icon leaves the rest in order" "$(icons)"
desktop icons obsidian folio >/dev/null
[[ $(icons) == "obsidian folio" ]] || fail "icons sets the whole list in the order given" "$(icons)"
desktop clear >/dev/null
[[ -z $(icons) ]] || fail "clear takes every icon off" "$(icons)"
pass "omarchy desktop removes, reorders, and clears icons"
