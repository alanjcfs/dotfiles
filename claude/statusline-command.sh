#!/bin/bash

# Read JSON input from stdin
input=$(cat)

# Save plan usage (5h/weekly) for the tmux status line (bin/claude-usage-tmux).
# Only subscribers get rate_limits, and only after a session's first response,
# so skip the write rather than clobber a good snapshot with nothing.
usage_file="${CLAUDE_USAGE_FILE:-${XDG_CACHE_HOME:-$HOME/.cache}/claude-usage.json}"
rate_limits=$(echo "$input" | jq -c '.rate_limits // empty | select(length > 0)' 2>/dev/null)
if [ -n "$rate_limits" ]; then
  mkdir -p "$(dirname "$usage_file")"
  echo "$rate_limits" >"$usage_file.$$" && mv "$usage_file.$$" "$usage_file"
fi

# Extract fields from JSON
cwd=$(echo "$input" | jq -r '.workspace.current_dir')
session_name=$(echo "$input" | jq -r '.session_name // empty')
output_style=$(echo "$input" | jq -r '.output_style.name // empty')
remaining=$(echo "$input" | jq -r '.context_window.remaining_percentage // empty')

# Get git info
git_info=""
if git -C "$cwd" rev-parse --git-dir > /dev/null 2>&1; then
  branch=$(git -C "$cwd" -c core.useBuiltinFSMonitor=false -c core.fsmonitor=false branch --show-current 2>/dev/null)
  if [ -n "$branch" ]; then
    if ! git -C "$cwd" -c core.useBuiltinFSMonitor=false -c core.fsmonitor=false diff --quiet 2>/dev/null || \
       ! git -C "$cwd" -c core.useBuiltinFSMonitor=false -c core.fsmonitor=false diff --cached --quiet 2>/dev/null; then
      git_info=" $(printf '\033[33m')±${branch}$(printf '\033[0m')"
    else
      git_info=" $(printf '\033[32m')${branch}$(printf '\033[0m')"
    fi
  fi
fi

# Build status line
status=""

if [ -n "$session_name" ]; then
  status="${status}$(printf '\033[36m')${session_name}$(printf '\033[0m') "
fi

short_dir="${cwd/#$HOME/\~}"
status="${status}$(printf '\033[34m')${short_dir}$(printf '\033[0m')"
status="${status}${git_info}"

if [ -n "$remaining" ]; then
  status="${status} $(printf '\033[90m')[ctx: ${remaining}%]$(printf '\033[0m')"
fi

if [ -n "$output_style" ] && [ "$output_style" != "default" ]; then
  status="${status} $(printf '\033[35m')[${output_style}]$(printf '\033[0m')"
fi

echo "$status"
