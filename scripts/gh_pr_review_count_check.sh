#!/bin/bash

# Writes the counts of open PRs awaiting your review (plus followups, PRs you
# reviewed that have new activity), and of your PRs with responses, to sentinel
# files so i3status' "read_file" modules can display them on the bar. The
# review+followup count goes to FOLLOWUP_SENTINEL when any followup exists
# (shown in another color), otherwise to REVIEW_SENTINEL; the other is emptied.
REVIEW_SENTINEL="/tmp/gh-pr-review-count"
FOLLOWUP_SENTINEL="/tmp/gh-pr-review-followup-count"
RESPONSE_SENTINEL="/tmp/gh-pr-response-count"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if [ -f "$HOME/.envvar" ]; then
    # shellcheck disable=SC1090
    source "$HOME/.envvar"
fi

if [ "${I3_WORKSTATION_STATUS:-1}" = "0" ]; then
    : > "$REVIEW_SENTINEL"
    : > "$FOLLOWUP_SENTINEL"
    : > "$RESPONSE_SENTINEL"
    exit 0
fi

prs=$("$SCRIPT_DIR/gh_pr_reviews.sh")

count_type() {
    # types are space-padded for fzf alignment
    grep -c "^$1 *"$'\t' <<< "$prs"
}

write_count() {
    local type="$1" label="$2" sentinel="$3" count
    count=$(count_type "$type")
    if [ "$count" -gt 0 ]; then
        echo "$label: $count" > "$sentinel"
    else
        : > "$sentinel"
    fi
}

review_count=$(count_type review)
followup_count=$(count_type followup)
total=$((review_count + followup_count))
review_sentinel="$REVIEW_SENTINEL"
if [ "$followup_count" -gt 0 ]; then
    review_sentinel="$FOLLOWUP_SENTINEL"
fi
: > "$REVIEW_SENTINEL"
: > "$FOLLOWUP_SENTINEL"
if [ "$total" -gt 0 ]; then
    echo "PR Reviews: $total" > "$review_sentinel"
fi
write_count response "PR Responses" "$RESPONSE_SENTINEL"
