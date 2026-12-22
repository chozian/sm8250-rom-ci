#!/usr/bin/env bash
# Compare the repo's GitHub settings with config/github/, or apply them.
# Usage: repo-settings.sh [--check | --apply]
#   --check  Report drift without changing anything (default).
#   --apply  Change live settings to match the files. Needs repo admin rights.
# Exit codes: 0 in sync, 1 drift, 2 error or something couldn't be verified.
# Undeclared rulesets and environments are reported, never deleted.
set -euo pipefail

readonly REPO=chozian/sm8250-rom-ci
config=$(cd "$(dirname "$0")/../config/github" && pwd)
mode=${1:---check}
if [[ $# -gt 1 || ($mode != --check && $mode != --apply) ]]; then
  echo "usage: repo-settings.sh [--check | --apply]" >&2
  exit 2
fi

drift=0
unverified=0
die() {
  echo "error: $*" >&2
  exit 2
}

# get PATH: read an endpoint into $status and $body. Handles error statuses itself.
get() {
  local response
  response=$(gh api -i "repos/$REPO$1" 2>/dev/null) || true
  response=${response//$'\r'/}
  status=$(awk 'NR == 1 { print $2 }' <<<"$response")
  body=$(sed '1,/^$/d' <<<"$response")
  [[ $status =~ ^[0-9]{3}$ ]] || die "no response from GitHub for $1"
  [[ -n $body ]] || body=null
}

# send METHOD PATH [JSON]
send() {
  echo "  $1 $2"
  if [[ $# -eq 3 ]]; then
    gh api -X "$1" "repos/$REPO$2" --input - <<<"$3" >/dev/null || die "$1 $2 failed"
  else
    gh api -X "$1" "repos/$REPO$2" >/dev/null || die "$1 $2 failed"
  fi
}

cannot_verify() {
  echo "UNVERIFIED  $1: $2"
  unverified=1
}

# Compare only declared keys, so new GitHub fields aren't drift. Array order doesn't
# matter, but extra array items do. A missing top-level key means that GitHub hid it.
# shellcheck disable=SC2016 # $variables below belong to jq
compare='
  def ordered: sort_by(if type == "object" then (.type // "") + (.context // "") + (.name // "") else . end);
  def diffs($path; $want; $have):
    if ($want | type) == "object" and ($have | type) == "object" then
      $want | keys[] as $key
      | if $have | has($key) then diffs($path + [$key]; $want[$key]; $have[$key])
        elif $path == [] then {kind: "UNVERIFIED", path: [$key]}
        else {kind: "DRIFT", path: ($path + [$key]), want: $want[$key], have: null} end
    elif ($want | type) == "array" and ($have | type) == "array"
         and ($want | length) == ($have | length) then
      ($want | ordered) as $w | ($have | ordered) as $h
      | range($w | length) as $i
      | diffs($path + [$w[$i] | if type == "object" then .type // .context // .name // $i else $i end]; $w[$i]; $h[$i])
    elif $want == $have then empty
    else {kind: "DRIFT", path: $path, want: $want, have: $have} end;
  diffs([]; $want; $have)
  | (.path | map(tostring) | join(".")) as $path
  | if .kind == "DRIFT" and .path == [] and .have == null
    then "DRIFT       \($label): declared but not set on GitHub"
    elif .kind == "DRIFT"
    then "DRIFT       \($label): \($path) declared=\(.want | tojson) live=\(.have | tojson)"
    else "UNVERIFIED  \($label): \($path) is hidden from this credential" end'

# matches LABEL WANTED_JSON LIVE_JSON: print differences; succeed if there is no drift.
matches() {
  local lines
  lines=$(jq -nr --arg label "$1" --argjson want "$2" --argjson have "$3" "$compare") ||
    die "could not compare $1"
  [[ -z $lines ]] || echo "$lines"
  [[ $lines != *UNVERIFIED\ * ]] || unverified=1
  if [[ $lines == *DRIFT\ * ]]; then
    drift=1
    return 1
  fi
}

applying() { [[ $mode == --apply ]]; }

sync_repository() {
  local want
  want=$(jq . "$config/repository.json")
  get ""
  [[ $status == 200 ]] || { cannot_verify repository "HTTP $status"; return; }
  if ! matches repository "$want" "$body" && applying; then
    send PATCH "" "$want"
  fi
}

# Features switched on with PUT and off with DELETE.
sync_security() {
  local name want have
  while read -r name want; do
    get "/$name"
    case $status in
      204) have=true ;;
      404) have=false ;;
      200) have=$(jq 'if has("enabled") then .enabled else null end' <<<"$body") ;;
      *) cannot_verify "$name" "HTTP $status"; continue ;;
    esac
    if ! matches security "{\"$name\": $want}" "{\"$name\": $have}" && applying; then
      if [[ $want == true ]]; then send PUT "/$name"; else send DELETE "/$name"; fi
    fi
  done < <(jq -r 'to_entries[] | "\(.key) \(.value)"' "$config/security.json")
}

sync_actions() {
  local name want
  while read -r name; do
    want=$(jq --arg name "$name" '.[$name]' "$config/actions.json")
    get "/actions/$name"
    # GitHub answers 409 for selected-actions while every action is still allowed.
    if [[ $status == 409 && $name == permissions/selected-actions ]]; then
      body=null
    elif [[ $status != 200 ]]; then
      cannot_verify "actions/$name" "HTTP $status"
      continue
    fi
    if ! matches "actions/$name" "$want" "$body" && applying; then
      send PUT "/actions/$name" "$want"
    fi
  done < <(jq -r 'keys_unsorted[]' "$config/actions.json")
}

report_undeclared() { # KIND LIVE_NAMES DIRECTORY
  local name
  while IFS= read -r name; do
    [[ -n $name ]] || continue
    if ! jq -se --arg name "$name" 'any(.[]; .name == $name)' "$config/$3"/*.json >/dev/null; then
      echo "DRIFT       $1 $name: exists but isn't declared"
      drift=1
    fi
  done <<<"$2"
}

sync_environments() {
  local file want name path live policies id
  get "/environments?per_page=100"
  [[ $status == 200 ]] || { cannot_verify environments "HTTP $status"; return; }
  report_undeclared environment "$(jq -r '.environments[].name' <<<"$body")" environments

  for file in "$config"/environments/*.json; do
    want=$(jq . "$file")
    name=$(jq -r .name "$file")
    path=/environments/$name
    get "$path"
    if [[ $status == 404 ]]; then
      live=null
    elif [[ $status == 200 ]]; then
      # Reshape the response into the format that PUT accepts.
      live=$(jq '
        [.protection_rules[]? | select(.type == "required_reviewers")][0] as $review
        | { wait_timer: ([.protection_rules[]? | select(.type == "wait_timer") | .wait_timer][0] // 0),
            prevent_self_review: ($review.prevent_self_review // false),
            reviewers: [$review.reviewers[]? | {type, id: .reviewer.id}],
            deployment_branch_policy }' <<<"$body")
      if jq -e '.can_admins_bypass == true' <<<"$body" >/dev/null; then
        echo "NOTE        environment $name: admins can bypass approval; turn this off in the web UI"
      fi
    else
      cannot_verify "environment $name" "HTTP $status"
      continue
    fi
    if ! matches "environment $name" "$(jq .settings <<<"$want")" "$live" && applying; then
      send PUT "$path" "$(jq .settings <<<"$want")"
    fi

    policies='[]'
    if [[ $live != null ]] || applying; then
      get "$path/deployment-branch-policies?per_page=100"
      # 404 means that the environment has no custom branch policies.
      if [[ $status == 200 ]]; then
        policies=$(jq '[.branch_policies[] | {id, name, type: (.type // "branch")}]' <<<"$body")
      elif [[ $status != 404 ]]; then
        cannot_verify "environment $name branch policies" "HTTP $status"
        continue
      fi
    fi
    if ! matches "environment $name branch_policies" "$(jq .branch_policies <<<"$want")" "$policies" && applying; then
      while IFS= read -r policy; do
        send POST "$path/deployment-branch-policies" "$policy"
      done < <(jq -c --argjson live "$policies" '.branch_policies[] | select([.] - ($live | map(del(.id))) != [])' <<<"$want")
      while IFS= read -r id; do
        send DELETE "$path/deployment-branch-policies/$id"
      done < <(jq -r --argjson live "$policies" '.branch_policies as $want | $live[] | select([del(.id)] - $want != []) | .id' <<<"$want")
    fi
  done
}

sync_rulesets() {
  local file want name id rulesets
  get "/rulesets?per_page=100&includes_parents=false"
  [[ $status == 200 ]] || { cannot_verify rulesets "HTTP $status"; return; }
  rulesets=$body
  report_undeclared ruleset "$(jq -r '.[].name' <<<"$rulesets")" rulesets

  for file in "$config"/rulesets/*.json; do
    want=$(jq . "$file")
    name=$(jq -r .name "$file")
    id=$(jq -r --arg name "$name" '[.[] | select(.name == $name) | .id][0] // empty' <<<"$rulesets")
    if [[ -z $id ]]; then
      matches "ruleset $name" "$want" null || true
      if applying; then send POST /rulesets "$want"; fi
      continue
    fi
    get "/rulesets/$id"
    [[ $status == 200 ]] || { cannot_verify "ruleset $name" "HTTP $status"; continue; }
    if ! matches "ruleset $name" "$want" "$body" && applying; then
      send PUT "/rulesets/$id" "$want"
    fi
  done
}

# Stop before the first write unless this credential can administer the repo.
require_admin() {
  local id
  get ""
  if [[ $status != 200 ]] || ! jq -e '.permissions.admin == true' <<<"$body" >/dev/null; then
    die "--apply needs a credential with admin rights on $REPO"
  fi
  # The field above describes the user, not a fine-grained token's own limits. Reading
  # a ruleset's history needs Administration write, so use that to test the token.
  get "/rulesets?per_page=1&includes_parents=false"
  [[ $status == 200 ]] || die "could not list rulesets: HTTP $status"
  id=$(jq -r '.[0].id // empty' <<<"$body")
  if [[ -n $id ]]; then
    get "/rulesets/$id/history?per_page=1"
    [[ $status == 200 ]] ||
      die "--apply needs a credential that can write repository settings (ruleset history: HTTP $status)"
  fi
}

if applying; then require_admin; fi
sync_repository
sync_security
sync_actions
sync_environments
sync_rulesets

if applying; then
  [[ $unverified -eq 0 ]] || die "some settings could not be read; run --check"
  echo "Applied. Run --check to confirm."
elif [[ $unverified -eq 1 ]]; then
  exit 2
elif [[ $drift -eq 1 ]]; then
  exit 1
else
  echo "In sync."
fi
