#!/bin/sh
# Tests for claude-usage-tmux. Run: sh bin/test-claude-usage-tmux.sh
set -u

script="$(dirname "$0")/claude-usage-tmux"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
now=$(date +%s)
fails=0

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
