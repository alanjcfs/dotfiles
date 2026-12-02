#!/bin/sh
# Tests for claude-usage-tmux. Run: sh bin/test-claude-usage-tmux.sh
set -u

script="$(dirname "$0")/claude-usage-tmux"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
now=$(date +%s)
fails=0

# Fake tmux and ps, so tests control which panes exist and what runs in them.
# FAKE_PS is what `ps -o args=` prints; FAKE_TMUX_FAIL makes tmux fail as it
# does with no server running.
mkdir "$tmp/fakebin"
cat >"$tmp/fakebin/tmux" <<'EOF'
#!/bin/sh
[ -n "${FAKE_TMUX_FAIL:-}" ] && exit 1
printf '/dev/ttys001\n/dev/ttys002\n'
EOF
cat >"$tmp/fakebin/ps" <<'EOF'
#!/bin/sh
printf '%s\n' "$FAKE_PS"
EOF
chmod +x "$tmp/fakebin/tmux" "$tmp/fakebin/ps"
PATH="$tmp/fakebin:$PATH"
export FAKE_PS="-zsh
claude --continue"

check() { # name, cache-file contents (or "" for no file), expected output
  rm -f "$tmp/usage.json"
  [ -n "$2" ] && printf '%s' "$2" >"$tmp/usage.json"
  got=$(CLAUDE_USAGE_FILE="$tmp/usage.json" sh "$script")
  if [ "$got" = "$3" ]; then
    echo "ok   $1"
  else
    echo "FAIL $1: expected '$3', got '$got'"
    fails=$((fails + 1))
  fi
}

check "missing file prints nothing" "" ""
check "garbage file prints nothing" "not json" ""
check "5h window: remaining percent and reset" \
  "{\"five_hour\":{\"used_percentage\":42,\"resets_at\":$((now + 3*3600 + 2*60 + 30))}}" \
  "✻ 58% 3:02"
check "both windows" \
  "{\"five_hour\":{\"used_percentage\":10.4,\"resets_at\":$((now + 600 + 30))},\"seven_day\":{\"used_percentage\":20,\"resets_at\":$((now + 86400))}}" \
  "✻ 90% 0:10 · w 80%"
check "expired 5h window is hidden" \
  "{\"five_hour\":{\"used_percentage\":99,\"resets_at\":$((now - 1))},\"seven_day\":{\"used_percentage\":20,\"resets_at\":$((now + 86400))}}" \
  "✻ w 80%"
check "everything expired prints nothing" \
  "{\"five_hour\":{\"used_percentage\":99,\"resets_at\":$((now - 1))}}" \
  ""

# Only show usage while a tmux pane is running Claude Code.
snapshot="{\"five_hour\":{\"used_percentage\":42,\"resets_at\":$((now + 3*3600 + 2*60 + 30))}}"
with_ps() { # name, fake ps output, expected
  saved_ps=$FAKE_PS
  FAKE_PS=$2
  check "$1" "$snapshot" "$3"
  FAKE_PS=$saved_ps
}
with_ps "no Claude pane hides usage" "-zsh
nvim README.md" ""
with_ps "native install (claude by path) shows usage" "-zsh
/Users/me/.local/bin/claude" "✻ 58% 3:02"
with_ps "npm install (node .../claude) shows usage" "node /usr/local/lib/node_modules/.bin/claude --resume" "✻ 58% 3:02"
with_ps "claude in an argument doesn't count" "vim claude.txt
bash /Users/me/.claude/statusline-command.sh" ""
export FAKE_TMUX_FAIL=1
check "no tmux server hides usage" "$snapshot" ""
unset FAKE_TMUX_FAIL

# Writer side: claude/statusline-command.sh saves rate_limits for the reader.
statusline="$(dirname "$0")/../claude/statusline-command.sh"
rl="{\"five_hour\":{\"used_percentage\":42,\"resets_at\":$((now + 3600))}}"

rm -f "$tmp/usage.json"
echo "{\"workspace\":{\"current_dir\":\"$tmp\"},\"rate_limits\":$rl}" |
  CLAUDE_USAGE_FILE="$tmp/usage.json" bash "$statusline" >/dev/null
if [ "$(jq -c . "$tmp/usage.json" 2>/dev/null)" = "$(echo "$rl" | jq -c .)" ]; then
  echo "ok   statusline saves rate_limits"
else
  echo "FAIL statusline saves rate_limits"; fails=$((fails + 1))
fi

echo "{\"workspace\":{\"current_dir\":\"$tmp\"}}" |
  CLAUDE_USAGE_FILE="$tmp/usage.json" bash "$statusline" >/dev/null
if [ "$(jq -c . "$tmp/usage.json" 2>/dev/null)" = "$(echo "$rl" | jq -c .)" ]; then
  echo "ok   statusline keeps snapshot when rate_limits is absent"
else
  echo "FAIL statusline keeps snapshot when rate_limits is absent"; fails=$((fails + 1))
fi

[ "$fails" -eq 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
