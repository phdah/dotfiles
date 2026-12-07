#!/bin/bash

# Lists open PRs across all `gh`-authenticated hosts that need your attention.
# Shared by the `pr-review` fzf picker and the i3status check.
#   review:   you are requested as a reviewer
#   response: you authored it and the latest human activity (comment or
#             review) is from someone else; your own comment or a new commit
#             clears it
#   followup: you reviewed it (not authored, latest review not APPROVED) and
#             the latest human activity (comment, review or commit) is from
#             someone else; your own comment, review or commit clears it. A PR
#             listed as review is not repeated as followup. Unsubscribing from
#             or ignoring the PR on GitHub hides its followup; your own comment
#             or an @mention re-subscribes you, so it can return
# Bots and Atlantis (terraform-atlantis) comments and reviews are not counted as
# activity.
# Repos listed in ~/.gh_pr_exclude (one owner/name per line) are skipped.
# Output: one PR per line as "type<TAB>repo<TAB>title<TAB>url"

HOSTS_FILE="$HOME/.config/gh/hosts.yml"
EXCLUDE_FILE="$HOME/.gh_pr_exclude"

[ -f "$HOSTS_FILE" ] || exit 0

QUERY='
fragment pr on PullRequest {
  title url repository { nameWithOwner }
  timelineItems(last: 100, itemTypes: [ISSUE_COMMENT, PULL_REQUEST_REVIEW, PULL_REQUEST_COMMIT]) {
    nodes {
      __typename
      ... on IssueComment { author { __typename login } }
      ... on PullRequestReview { state author { __typename login } }
      ... on PullRequestCommit { commit { author { user { login } } } }
    }
  }
}
query {
  viewer { login }
  review: search(query: "is:pr is:open archived:false review-requested:@me", type: ISSUE, first: 100) { nodes { ...pr } }
  mine: search(query: "is:pr is:open archived:false author:@me", type: ISSUE, first: 100) { nodes { ...pr } }
  followup: search(query: "is:pr is:open archived:false reviewed-by:@me -author:@me", type: ISSUE, first: 100) {
    nodes { ...pr ... on PullRequest { viewerSubscription latestOpinionatedReviews(first: 100) { nodes { author { login } state } } } }
  }
}'

JQ='
.data.viewer.login as $me
| def row($type): "\($type)\t\(.repository.nameWithOwner)\t\(.title)\t\(.url)";
  def human: .author.__typename != "Bot" and .author.login != "terraform-atlantis";
  (.data.review.nodes[] | row("review  ")),
  (.data.mine.nodes[]
    | select(
        [.timelineItems.nodes[] | select(human)] | last
        | . != null and .__typename != "PullRequestCommit" and .author.login != $me
      )
    | row("response")),
  ([.data.review.nodes[].url] as $requested
    | .data.followup.nodes[]
    | select(
        (.url | IN($requested[]) | not)
        and (.viewerSubscription | IN("UNSUBSCRIBED","IGNORED") | not)
        and ([.latestOpinionatedReviews.nodes[]
              | select(.author.login == $me and .state == "APPROVED")] | length == 0)
        and (
          [.timelineItems.nodes[]
            | select(human
                     and (.__typename != "PullRequestReview" or .state != "PENDING"))]
          | last
          | . != null
            and (if .__typename == "PullRequestCommit" then .commit.author.user.login
                 else .author.login end) != $me
        )
      )
    | row("followup"))'

for host in $(grep -E '^[^[:space:]#]+:' "$HOSTS_FILE" | sed 's/:$//'); do
    GH_HOST="$host" gh api graphql -f query="$QUERY" --jq "$JQ" 2>/dev/null
done | awk -F'\t' -v exclude="$EXCLUDE_FILE" '
    BEGIN {
        while ((getline line < exclude) > 0) {
            gsub(/^[[:space:]]+|[[:space:]]+$/, "", line)
            if (line != "" && line !~ /^#/) skip[line] = 1
        }
    }
    !($2 in skip)'
