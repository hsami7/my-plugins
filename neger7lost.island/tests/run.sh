#!/usr/bin/env bash
# Run every test: the pure model under node, then the hook against a throwaway runtime dir.
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
node "$here/tests/model.test.js"
node "$here/tests/plugin.test.mjs"
python3 -I "$here/tests/calendar_test.py"
python3 -I "$here/tests/t3_test.py"
python3 -I "$here/tests/phone_test.py"

# Shelf clipboard integration with no live clipboard or device.
(
  mock=$(mktemp -d)
  trap 'rm -rf "$mock"' EXIT
  export HOME="$mock" PATH="$mock:$PATH"
  "$here/bin/island-setup" vps-rename local "Desk Laptop" >/dev/null
  [[ $(jq -r .laptopName "$HOME/.config/omarchy/neger7lost-island.json") == "Desk Laptop" ]]
  cat >"$mock/wl-paste" <<'MOCK'
#!/bin/bash
case "$*" in
  --list-types) echo "${TYPES:-text/uri-list}" ;;
  "--no-newline --type text/uri-list") echo "file:///tmp/sample" ;;
  "--no-newline --type text") printf 'test message' ;;
  *) exit 1 ;;
esac
MOCK
  cat >"$mock/localsend-cli" <<'MOCK'
#!/bin/bash
[[ $# == 5 && $1 == send && $2 == --to && $3 == "My Phone" && $4 == --text && $5 == - && $(cat) == "test message" ]]
MOCK
  chmod +x "$mock/wl-paste" "$mock/localsend-cli"
  [[ $("$here/bin/island-clipboard" files) == file:///tmp/sample ]]
  if TYPES=text/plain "$here/bin/island-clipboard" files; then exit 1; fi
  "$here/bin/island-clipboard" send "My Phone"
)
echo "ok - laptop rename and shelf clipboard"

# ---- sign-in helper: bad input is refused, the file is private, secrets are never printed
oh=$(mktemp -d)
ob="$here/bin/island-oauth"
[[ $(HOME=$oh python3 -I "$ob" status | jq -r '.accounts.google.connected') == false ]]
if echo '{"client_id":"bad id"}' | HOME=$oh python3 -I "$ob" setup google 2>/dev/null; then exit 1; fi
[[ ! -e $oh/.config/omarchy/neger7lost-island-oauth.json ]]
echo '{"client_id":"abcdefgh1234.apps.googleusercontent.com","client_secret":"s3cret-test-value"}' | HOME=$oh python3 -I "$ob" setup google >/dev/null
[[ $(HOME=$oh python3 -I "$ob" status | jq -r '.accounts.google.configured') == true ]]
[[ $(stat -c %a "$oh/.config/omarchy/neger7lost-island-oauth.json") == 600 ]]
if HOME=$oh python3 -I "$ob" status | grep -q 's3cret-test-value'; then exit 1; fi
rm -rf "$oh"
echo "ok - sign-in helper"

export XDG_RUNTIME_DIR=$(mktemp -d)
trap 'rm -rf "$XDG_RUNTIME_DIR"' EXIT
hook="$here/bin/island-hook"
state="$XDG_RUNTIME_DIR/neger7lost-island/state.json"

echo '{"session_id":"s1","cwd":"/tmp/proj"}' | "$hook" claude UserPromptSubmit
echo '{"session_id":"s1","tool_name":"Bash","tool_input":{"command":"<img src=x>"}}' | "$hook" claude PermissionRequest
[[ $(jq -r '.sessions["claude:s1"].state' "$state") == waiting ]]
[[ $(jq -r '.events[-1].level' "$state") == permission ]]
echo '{"session_id":"s1"}' | "$hook" claude Stop
echo '{"session_id":"s1"}' | "$hook" claude Stop
[[ $(jq '[.events[] | select(.level == "done")] | length' "$state") == 1 ]]
echo '{"session_id":"s1","notification_type":"idle_prompt","message":"Claude is waiting for your input"}' | "$hook" claude Notification
[[ $(jq -r '.sessions["claude:s1"].state' "$state") == idle ]]
[[ $(echo '{}' | "$hook" antigravity Stop) == '{}' ]]
echo 'not json' | "$hook" codex Stop
# A detached server has no window in its parent chain: the launcher's hint decides.
echo '{"session_id":"s6"}' | ISLAND_TEST_HOST=unknown ISLAND_HOST=t3 "$hook" opencode idle
[[ $(jq -r '.sessions["opencode:s6"].host' "$state") == t3 ]]
echo '{"session_id":"s7"}' | ISLAND_TEST_HOST=unknown ISLAND_HOST=terminal "$hook" opencode idle
[[ $(jq -r '.sessions["opencode:s7"].host' "$state") == terminal ]]
echo '{"session_id":"s8"}' | ISLAND_TEST_HOST=t3 "$hook" opencode idle
[[ $(jq -r '.sessions["opencode:s8"].host' "$state") == t3 ]]
echo '{"session_id":"s1"}' | "$hook" claude SessionEnd
[[ $(jq '.sessions | has("claude:s1")' "$state") == false ]]
"$hook" nobody Stop </dev/null
# The OpenCode bridge is a V2 plugin: a default definition with an id and setup.
tmpjs=$(mktemp --suffix=.mjs)
cp "$here/integrations/opencode/neger7lost-island.js" "$tmpjs"
node --check "$tmpjs"
rm -f "$tmpjs"
echo "ok - hook"

# ---- interruptions and errors: never stuck "working", never a false "finished"
st() { jq -r ".sessions[\"$1\"].state" "$state"; }
att() { jq -r ".sessions[\"$1\"].attention.level // \"none\"" "$state"; }
dones() { jq "[.events[] | select(.key == \"$1\" and .level == \"done\")] | length" "$state"; }
h() { echo "$2" | ISLAND_TEST_HOST=terminal "$hook" "$1" "$3"; }
# Esc / Ctrl+C mid-turn sends no Stop: Claude's idle_prompt settles it, quietly.
h claude '{"session_id":"i1","cwd":"/tmp/p"}' UserPromptSubmit
h claude '{"session_id":"i1","tool_name":"Bash","tool_input":{"command":"sleep 9"}}' PreToolUse
h claude '{"session_id":"i1","notification_type":"idle_prompt","message":"Claude is waiting for your input"}' Notification
[[ $(st claude:i1) == idle && $(dones claude:i1) == 0 ]]
# A denied permission (no Stop follows) doesn't stay "needs permission" forever.
h claude '{"session_id":"i2"}' UserPromptSubmit
h claude '{"session_id":"i2","tool_name":"Bash","tool_input":{"command":"rm x"}}' PermissionRequest
h claude '{"session_id":"i2","notification_type":"idle_prompt","message":"waiting for your input"}' Notification
[[ $(st claude:i2) == idle ]]
# The async PreToolUse can land after the permission request: it stays waiting.
h claude '{"session_id":"i3"}' UserPromptSubmit
h claude '{"session_id":"i3","tool_name":"Bash","tool_input":{"command":"rm y"}}' PermissionRequest
h claude '{"session_id":"i3","tool_name":"Bash","tool_input":{"command":"rm y"}}' PreToolUse
[[ $(st claude:i3) == waiting ]]
# Claude's permission Notification after the request doesn't ring a second time.
n=$(jq '.events | length' "$state")
h claude '{"session_id":"i3","notification_type":"permission_prompt","message":"Claude needs your permission"}' Notification
[[ $(jq '.events | length' "$state") == "$n" ]]
# Manual /compact between turns: not "working".
h claude '{"session_id":"i4"}' Stop
h claude '{"session_id":"i4","trigger":"manual"}' PreCompact
[[ $(st claude:i4) != working ]]
# Auto-compaction mid-turn keeps the turn, so its Stop still says "finished".
h claude '{"session_id":"i5"}' UserPromptSubmit
h claude '{"session_id":"i5","trigger":"auto"}' PreCompact
h claude '{"session_id":"i5","source":"compact"}' SessionStart
h claude '{"session_id":"i5","last_assistant_message":"done"}' Stop
[[ $(dones claude:i5) == 1 ]]
# A sub-agent's tool call after the turn ended doesn't revive "working".
h claude '{"session_id":"i6"}' UserPromptSubmit
h claude '{"session_id":"i6"}' Stop
h claude '{"session_id":"i6","agent_id":"sub1","tool_name":"Read","tool_input":{}}' PreToolUse
[[ $(st claude:i6) == idle ]]
# API errors read as words, not codes, and are errors, not finishes.
h claude '{"session_id":"i7"}' UserPromptSubmit
h claude '{"session_id":"i7","error":"rate_limit"}' StopFailure
[[ $(att claude:i7) == error && $(dones claude:i7) == 0 ]]
jq -e '.sessions["claude:i7"].attention.message | test("rate limit")' "$state" >/dev/null
# Codex: an aborted turn (Stop with nothing said) is not a finish.
h codex '{"session_id":"c1"}' UserPromptSubmit
h codex '{"session_id":"c1"}' Stop
[[ $(st codex:c1) == idle && $(dones codex:c1) == 0 ]]
# Antigravity: an error / a cancel are not finishes.
h antigravity '{"conversationId":"g1"}' PreInvocation >/dev/null
h antigravity '{"conversationId":"g1","terminationReason":"TERMINATION_REASON_ERROR","error":"RESOURCE_EXHAUSTED"}' Stop >/dev/null
[[ $(att antigravity:g1) == error && $(dones antigravity:g1) == 0 ]]
h antigravity '{"conversationId":"g2"}' PreInvocation >/dev/null
h antigravity '{"conversationId":"g2","terminationReason":"TERMINATION_REASON_USER_CANCELED"}' Stop >/dev/null
[[ $(st antigravity:g2) == idle && $(dones antigravity:g2) == 0 ]]
# OpenCode: interrupted by you is quiet; by shutdown is an error; a retry keeps working.
h opencode '{"session_id":"o1"}' busy
h opencode '{"session_id":"o1","reason":"user"}' interrupted
[[ $(st opencode:o1) == idle && $(dones opencode:o1) == 0 ]]
h opencode '{"session_id":"o2"}' busy
h opencode '{"session_id":"o2","reason":"shutdown"}' interrupted
[[ $(att opencode:o2) == error ]]
h opencode '{"session_id":"o3"}' busy
h opencode '{"session_id":"o3","message":"Rate limited (attempt 2)"}' retry
[[ $(st opencode:o3) == working ]]
echo "ok - interruptions and errors"

# Answering from the island: the hook waits, the island writes a reply, the
# hook prints Claude's decision (with the suggested rule for "always").
dir="$XDG_RUNTIME_DIR/neger7lost-island"
touch "$dir/alive"
out=$(mktemp)
echo '{"session_id":"s2","cwd":"/tmp/p","tool_name":"Edit","tool_input":{"file_path":"/tmp/p/a.ts","old_string":"x","new_string":"y"},"permission_suggestions":[{"type":"addRules"}]}' \
  | ISLAND_TEST_HOST=terminal "$hook" claude PermissionRequest >"$out" &
waiter=$!
for _ in $(seq 50); do id=$(jq -r '.sessions["claude:s2"].request.id // empty' "$state" 2>/dev/null); [[ -n $id ]] && break; sleep 0.1; done
[[ $(jq -r '.sessions["claude:s2"].request.detail' "$state") == $'- x\n+ y' ]]
printf '{"behavior":"always"}' > "$dir/replies/$id"
wait "$waiter"
[[ $(jq -r '.hookSpecificOutput.decision.behavior' "$out") == allow ]]
[[ $(jq -r '.hookSpecificOutput.decision.updatedPermissions[0].type' "$out") == addRules ]]
[[ $(jq -r '.sessions["claude:s2"].state' "$state") == working ]]

# Codex inside T3 Code: T3 answers, the island never waits.
echo '{"session_id":"s3","tool_name":"Bash","tool_input":{"command":"ls"}}' | ISLAND_TEST_HOST=t3 timeout 3 "$hook" codex PermissionRequest
jq -e '(.sessions["codex:s3"] == null) and ([.events[] | select(.key == "codex:s3")] | length == 0)' "$state" >/dev/null

# Island gone while waiting: step aside so the terminal prompt decides.
echo '{"session_id":"s4","tool_name":"Bash","tool_input":{"command":"ls"}}' | ISLAND_TEST_HOST=terminal "$hook" claude PermissionRequest >"$out" &
waiter=$!
sleep 0.5; touch -d '-1 min' "$dir/alive"
timeout 5 tail --pid=$waiter -f /dev/null
[[ ! -s $out ]]
rm -f "$out"
# Questions: the island answers by option index; the hook hands Claude the labels.
cat >"$out.q" <<'JSON'
{"session_id":"s5","tool_name":"AskUserQuestion","tool_input":{"questions":[{"question":"Which framework?","header":"Framework","multiSelect":false,"options":[{"label":"React"},{"label":"Vue"}]},{"question":"Extras?","header":"Extras","multiSelect":true,"options":[{"label":"Tests"},{"label":"Docs"},{"label":"CI"}]}]}}
JSON
touch "$dir/alive"
ISLAND_TEST_HOST=t3 "$hook" claude AskQuestion <"$out.q" >"$out" &
waiter=$!
for _ in $(seq 50); do id=$(jq -r '.sessions["claude:s5"].request.id // empty' "$state" 2>/dev/null); [[ -n $id ]] && break; sleep 0.1; done
[[ $(jq -r '.sessions["claude:s5"].request.questions[1].options[2].label' "$state") == CI ]]
printf '{"behavior":"answer","picks":[[1],[0,2]]}' > "$dir/replies/$id"
wait "$waiter"
[[ $(jq -r '.hookSpecificOutput.permissionDecision' "$out") == allow ]]
[[ $(jq -r '.hookSpecificOutput.updatedInput.answers["Which framework?"]' "$out") == Vue ]]
[[ $(jq -r '.hookSpecificOutput.updatedInput.answers["Extras?"]' "$out") == "Tests, CI" ]]
[[ $(jq -r '.hookSpecificOutput.updatedInput.questions | length' "$out") == 2 ]]
# Custom answers use the same bounded question flow as button choices.
touch "$dir/alive"
ISLAND_TEST_HOST=t3 "$hook" claude AskQuestion <"$out.q" >"$out" &
waiter=$!
for _ in $(seq 50); do id3=$(jq -r '.sessions["claude:s5"].request.id // empty' "$state" 2>/dev/null); [[ -n $id3 && $id3 != "$id" ]] && break; sleep 0.1; done
printf '{"behavior":"answer","picks":["Svelte",[1]]}' > "$dir/replies/$id3"
wait "$waiter"
jq -e '.hookSpecificOutput.updatedInput.answers["Which framework?"] == "Svelte"' "$out" >/dev/null
# A bad pick (two answers to a single-choice question) hands the question back.
ISLAND_TEST_HOST=t3 "$hook" claude AskQuestion <"$out.q" >"$out" &
waiter=$!
for _ in $(seq 50); do id2=$(jq -r '.sessions["claude:s5"].request.id // empty' "$state" 2>/dev/null); [[ -n $id2 && $id2 != "$id" ]] && break; sleep 0.1; done
printf '{"behavior":"answer","picks":[[0,1],[0]]}' > "$dir/replies/$id2"
wait "$waiter"
[[ ! -s $out ]]
rm -f "$out.q"
echo "ok - answering from the island"

[[ $("$here/bin/island-vps" '-oProxyCommand=sh') == *'bad target'* ]]
[[ $("$here/bin/island-vps" 'a;b@host') == *'bad target'* ]]
echo "ok - vps target validation"
oh="$XDG_RUNTIME_DIR/preferences"
# Changing preferences preserves other configuration, including server entries.
mkdir -p "$oh/.config/omarchy"
cfg="$oh/.config/omarchy/neger7lost-island.json"
echo '{"vps":[{"host":"local"}]}' > "$cfg"
HOME=$oh "$here/bin/island-setup" preferences '{"motion":0.5,"disabled":["music"]}'
jq -e '.motion == 0.5 and .vps[0].host == "local" and .disabled[0] == "music"' "$cfg" >/dev/null
if HOME=$oh "$here/bin/island-setup" preferences '{"vps":[]}' 2>/dev/null; then exit 1; fi
h claude '{"session_id":"usage"}' UserPromptSubmit
h claude '{"session_id":"usage","usage":{"input_tokens":14,"output_tokens":6},"total_cost_usd":0.123}' Stop
jq -e '.sessions["claude:usage"] | .tokens == 20 and .costUsd == 0.123 and .started > 0' "$state" >/dev/null
mkdir -p "$oh/bin"
printf '%s\n' '#!/bin/sh' 'echo "$*" >> "$HOME/reports"' > "$oh/bin/omarchy-shell"
chmod +x "$oh/bin/omarchy-shell"
HOME=$oh PATH="$oh/bin:$PATH" "$here/bin/island-run" build example true
HOME=$oh PATH="$oh/bin:$PATH" "$here/bin/island-run" deploy example sh -c 'exit 7' && exit 1 || [[ $? == 7 ]]
grep -q 'build example 100' "$oh/reports"
grep -q 'deploy example -1' "$oh/reports"
echo "ok - preferences, usage and job reporting"
jq -e '.daily.tokens == 20 and .daily.costUsd == 0.123 and (.sessions["claude:usage"].timeline|length)>0' "$state" >/dev/null
mkdir -p "$oh/Music/Lyrics" "$oh/shots"
echo '[00:02.00]Test' >"$oh/Music/Lyrics/Artist - Test.lrc"
[[ $(HOME=$oh "$here/bin/island-lyrics" "" Artist Test) == '[00:02.00]Test' ]]
touch "$oh/shots/example.png"
[[ $(OMASNAP_SCREENSHOT_DIR="$oh/shots" "$here/bin/island-shot" latest) == "file://$oh/shots/example.png" ]]
if OMASNAP_SCREENSHOT_DIR="$oh/shots" "$here/bin/island-shot" copy "file:///tmp/not-a-shot.png"; then exit 1; fi
"$here/bin/island-vps" local | jq -e '.ok and (.top[0].pid > 0) and (.gpu >= -1)' >/dev/null
echo "all tests passed"
