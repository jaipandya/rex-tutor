#!/bin/bash
# The blocks chapter on a real Rex server: tests/blocks_live.sh REX_BINARY
# Starts a server of its own in a new folder under /tmp, installs the bundle there and goes through
# the chapter as a learner would. Your own Rex, config and progress aren't touched. On a Rex without
# blocks it checks that the tutor says so and carries on. Takes under a minute.
set -u
BIN=${1:?usage: tests/blocks_live.sh REX_BINARY}; BIN=$(cd "$(dirname "$BIN")" && pwd)/$(basename "$BIN")
REPO=$(cd "$(dirname "$0")/.." && pwd)
H=$(mktemp -d /tmp/rt.XXXX); mkdir -p "$H/bin" "$H/state" "$H/.config/rex"; : > "$H/.config/rex/init.lua"
printf '#!/bin/sh\nexec "%s" "$@"\n' "$BIN" > "$H/bin/rex"; chmod +x "$H/bin/rex"
run() { env -u REX_BLOCK -u REX_SESSION -u REX_CONFIG -u REX_TUTOR_STATE -u XDG_CONFIG_HOME -u XDG_STATE_HOME -u XDG_DATA_HOME \
  HOME="$H" PATH="$H/bin:$PATH" REX_BIN_DIR="$H/bin" SHELL=/bin/sh REX_SERVER="unix://$H/r.sock" "$@"; }
rx() { run "$H/bin/rex" "$@"; }
# exec: $! is then the server itself, not a shell around it.
( cd "$H" && run true; exec env -u REX_BLOCK -u REX_SESSION -u REX_CONFIG -u XDG_CONFIG_HOME -u XDG_STATE_HOME -u XDG_DATA_HOME \
  HOME="$H" PATH="$H/bin:$PATH" REX_BIN_DIR="$H/bin" SHELL=/bin/sh REX_SERVER="unix://$H/r.sock" \
  "$BIN" server run --listen "unix://$H/r.sock" --state-dir "$H/state" --config "$H/.config/rex/init.lua" ) > "$H/server.log" 2>&1 &
SRV=$!
ST="$H/.local/state/rex-tutor"; FAILED=0
finish() { kill "$SRV" 2>/dev/null; wait "$SRV" 2>/dev/null; if [ "$FAILED" = 0 ]; then rm -rf "$H"; else echo "kept $H"; fi; }
trap finish EXIT
ok() { echo "ok    $1"; }
bad() { echo "FAIL  $1"; FAILED=1; sed -n 1,30p "$ST/screen" 2>/dev/null | sed $'s/\033\\[[0-9;]*m//g'
  echo; [ -n "${PANE:-}" ] && { echo "the Blocks shell:"; rx capture -s "$LAB" -b "$PANE" | grep -v '^$' | tail -12; }; }
until_true() { local what=$1; shift; for _ in $(seq 60); do if "$@" >/dev/null 2>&1; then ok "$what"; return 0; fi; sleep 0.25; done; bad "$what"; exit 1; }
at_step() { grep -q "\"id\": *\"$1\"" "$ST/context.json"; }
phase() { grep -q "\"phase\": *\"$1\"" "$ST/context.json"; }
chapter() { grep -q "\"chapter\": *\"$1\"" "$ST/progress.json"; }
screen_has() { sed $'s/\033\\[[0-9;]*m//g' "$ST/screen" | grep -q "$1"; }
declared() { rx block types | grep -q com.rextutor.today.card; }
not_declared() { ! declared; }
cards() { [ "$(rx api call session.view "{\"session_id\":\"$LAB\"}" | grep -o '"flavor": *"com.rextutor.today.card"' | wc -l | tr -d ' ')" = "$1" ]; }
key() { printf "$1" >> "$ST/keys"; }
tell() { echo "$1" > "$ST/command"; }
shell() { rx send -s "$LAB" -b "$PANE" --submit "$1" >/dev/null; }

for _ in $(seq 40); do [ -S "$H/r.sock" ] && break; sleep 0.25; done
rx version | head -3
cd "$H" || exit 1
rx new main >/dev/null
rx do "$REPO/dist/rex-tutor.lua" install=true | tail -1
start() { : >> "$ST/keys"; rx do "$H/.local/share/rex-tutor/rex-tutor.lua" helper=false "$@" >/dev/null; }
mkdir -p "$ST"
# Someone in the middle of the course asks for the chapter from the palette, with the tutor closed.
start goto=12-events; until_true "the tutor starts" phase intro; key '\r'; until_true "a step of another chapter" phase step
tell close; sleep 3.5
start goto=13-blocks

if ! rx block types | grep -q com.superlogical.viewer.file; then
  until_true "a Rex without blocks: the tutor says to update" screen_has "Update Rex"
  not_declared && ok "nothing declared" || bad "nothing declared"
  key '\r'; until_true "Enter goes back to the same step" phase step
  chapter 12-events && ok "in the same chapter" || bad "in the same chapter"
  rx config check >/dev/null 2>&1 && ok "Rex accepts the config" || bad "Rex accepts the config"
  exit $FAILED
fi

until_true "the chapter opens" phase intro
LAB=$(tr -d ' \n' < "$ST/progress.json" | grep -o '"lab":"session:[0-9a-f-]*' | grep -o 'session:.*')
until_true "the card is declared" declared
key '\r'; until_true "step: types" at_step types
PANE=$(grep -o '"S": *"block:[0-9a-f-]*"' "$ST/progress.json" | grep -o 'block:[0-9a-f-]*')
rx focus -s "$LAB" -b "$PANE" >/dev/null 2>&1 || rx block focus -s "$LAB" -b "$PANE" >/dev/null 2>&1
sleep 0.5
shell "export PATH=$H/bin:\$PATH"; sleep 0.5 # a login shell may put another rex first
shell 'rex block types'; until_true "types passes" at_step browser
shell 'rex block new com.superlogical.fs.browser @here.json'; until_true "browser passes" at_step viewer
BROWSER=$(rx api call session.view "{\"session_id\":\"$LAB\"}" | tr '{' '\n' | grep '"com.superlogical.fs.browser"' | grep -o 'block:[0-9a-f-]*' | head -1)
rx block call -s "$LAB" -b "$BROWSER" resize '{"columns":50,"rows":12}' >/dev/null 2>&1; sleep 0.6
rx capture -s "$LAB" -b "$BROWSER" | grep -q rex_tutor_today.lua && ok "the browser shows the card's file" || bad "the browser shows the card's file"
rx send -s "$LAB" -b "$BROWSER" $'\e[B\r' >/dev/null 2>&1
until_true "opening the file in the browser passes" at_step card
shell 'rex block new --split=below --label today com.rextutor.today.card'; until_true "card passes" at_step edit
shell "perl -pi -e 's/\"Today\"/\"My day\"/' rex_tutor_today.lua && rex config reload"; until_true "edit passes" at_step add
shell "rex block call -b today add '{\"text\":\"Ship it\"}'"; until_true "add passes" at_step built
cards 1 && ok "one card open" || bad "one card open"

# A crash: the program stops without cleaning up. Starting again resumes with the card still there.
ENGINE=$(pgrep -f "mode=coach keys=$ST/keys" | head -1); kill -9 "$ENGINE"; sleep 1
declared && ok "after a crash the card is still declared" || bad "after a crash the card is still declared"
start; until_true "starts again at the same step" at_step built
grep -q '"My day"' "$ST/blocks/rex_tutor_today.lua" && ok "the learner's edit is kept" || bad "the learner's edit is kept"

tell "goto 12-events"; until_true "leaving closes the card" cards 0
until_true "and takes its declaration away" not_declared
tell "goto 13-blocks"; until_true "coming back declares it again" declared
tell close; until_true "closing the tutor takes it away" not_declared
[ ! -e "$ST/blocks-on" ] && ok "no marker left" || bad "no marker left"
rx config check >/dev/null 2>&1 && ok "Rex accepts the config" || bad "Rex accepts the config"

# Uninstalling with the chapter and its card open leaves no dead pane behind.
start goto=13-blocks; until_true "open once more" declared
LAB=$(tr -d ' \n' < "$ST/progress.json" | grep -o '"lab":"session:[0-9a-f-]*' | grep -o 'session:.*')
rx block new -s "$LAB" --label today com.rextutor.today.card >/dev/null; until_true "a card is open" cards 1
rx do "$H/.local/share/rex-tutor/rex-tutor.lua" uninstall=true | tail -1
until_true "uninstalling closes the card" cards 0; until_true "and takes its declaration away" not_declared
exit $FAILED
