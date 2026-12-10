#!/bin/bash

# Writes the count of Backlog.md tasks that are not Done and due on or before
# tomorrow to a sentinel file so i3status' "read_file" module can display it on
# the bar. The sentinel is emptied when nothing matches.
# BACKLOG_TODO_BOARD, BACKLOG_TODO_SENTINEL and BACKLOG_TODO_TODAY override the
# defaults (used for testing).
BOARD="${BACKLOG_TODO_BOARD:-$HOME/vaults/work}"
SENTINEL="${BACKLOG_TODO_SENTINEL:-/tmp/backlog-todo-count}"
TODAY="${BACKLOG_TODO_TODAY:-$(date +%F)}"
CUTOFF=$(date -d "$TODAY +1 day" +%F)

shopt -s nullglob
files=("$BOARD"/backlog/tasks/*.md)
if [ "${#files[@]}" -eq 0 ]; then
    : > "$SENTINEL"
    exit 0
fi

# Only the frontmatter (first --- block) of each file is read.
count=$(awk -v cutoff="$CUTOFF" '
function value(line, key) {
    sub("^" key ":[ \t]*", "", line)
    gsub(/["\047\r]/, "", line)
    sub(/[ \t]+$/, "", line)
    return line
}
FNR == 1 { fm = ($0 ~ /^---[ \t\r]*$/) ? 1 : 2; status = ""; due = ""; next }
fm == 1 && /^---[ \t\r]*$/ {
    fm = 2
    due = substr(due, 1, 10)
    if (tolower(status) != "done" && due ~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]$/ && due <= cutoff) n++
    next
}
fm == 1 && /^status:/ { status = value($0, "status") }
fm == 1 && /^due_date:/ { due = value($0, "due_date") }
END { print n + 0 }
' "${files[@]}")

if [ "$count" -gt 0 ]; then
    echo "TODO: $count" > "$SENTINEL"
else
    : > "$SENTINEL"
fi
