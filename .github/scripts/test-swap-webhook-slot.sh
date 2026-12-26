#!/usr/bin/env bash
set -euo pipefail

script="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/swap-webhook-slot.sh"
MOCK_PRODUCTION=$(mktemp)
MOCK_EVENTS=$(mktemp)
MOCK_OUTPUT=$(mktemp)
export MOCK_PRODUCTION MOCK_EVENTS
trap 'rm -f -- "$MOCK_PRODUCTION" "$MOCK_EVENTS" "$MOCK_OUTPUT"' EXIT

export AZURE_RESOURCE_GROUP=test-rg AZURE_FUNCTIONAPP_NAME=test-app
export GITHUB_REPOSITORY=rbrands/Bergfest GITHUB_SHA=0123456789abcdef0123456789abcdef01234567

az() {
  local args=" $* "
  if [[ "$1 $2 $3 $4" == 'functionapp config appsettings list' ]]; then
    if [[ "$args" == *slotSetting* ]]; then
      if [[ "$MOCK_CASE" == nonsticky ]]; then echo false; else echo true; fi
    elif [[ "$args" == *' --slot staging '* ]]; then
      echo "$MOCK_STAGING"
    else
      cat "$MOCK_PRODUCTION"
    fi
  elif [[ "$1 $2 $3 $4" == 'functionapp config appsettings set' ]]; then
    if [[ "$args" == *'Disabled=true'* ]]; then
      echo true > "$MOCK_PRODUCTION"
      echo set:true >> "$MOCK_EVENTS"
      [[ "$MOCK_CASE" != set_failure ]]
    else
      echo false > "$MOCK_PRODUCTION"
      echo set:false >> "$MOCK_EVENTS"
    fi
  elif [[ "$1 $2 $3 $4" == 'functionapp deployment slot swap' ]]; then
    echo swap >> "$MOCK_EVENTS"
    [[ "$MOCK_CASE" != swap_failure ]]
  elif [[ "$1 $2" == 'functionapp show' ]]; then
    if [[ "$args" == *' --slot staging '* ]]; then
      echo test-app-staging.azurewebsites.net
    else
      echo test-app.azurewebsites.net
    fi
  elif [[ "$1 $2 $3 $4" == 'webapp log deployment list' ]]; then
    echo '{"type":"deployment","slotName":"staging","repoName":"rbrands/Bergfest"}'
  else
    echo "Unexpected Azure command: $*" >&2
    return 1
  fi
}

jq() {
  if [[ "$MOCK_CASE" == invalid_deployment ]]; then
    return 1
  elif [[ "$MOCK_CASE" == stale_deployment ]]; then
    echo 1111111111111111111111111111111111111111
  else
    echo "$GITHUB_SHA"
  fi
}

curl() {
  local url="${!#}"
  if [[ "$MOCK_CASE" == staging_failure && "$url" == *'test-app-staging.azurewebsites.net/'* ]]; then
    return 22
  fi
  if [[ "$MOCK_CASE" == production_failure && "$url" == *'test-app.azurewebsites.net/'* ]]; then
    return 22
  fi
  if [[ "$url" == *'/api/StravaWebhook?'* ]]; then
    printf "Verify token doesn't match.\n400"
  fi
}
export -f az jq curl

reset_case() {
  echo "$1" > "$MOCK_PRODUCTION"
  : > "$MOCK_EVENTS"
  export MOCK_STAGING=$2 MOCK_CASE=$3
}

expect_failure() {
  if bash "$script" > "$MOCK_OUTPUT" 2>&1; then
    echo "Expected failure for $MOCK_CASE." >&2
    exit 1
  fi
}

reset_case false true success
bash "$script" > "$MOCK_OUTPUT" 2>&1
[[ "$(cat "$MOCK_EVENTS")" == $'set:true\nswap\nset:false' ]]
[[ "$(cat "$MOCK_PRODUCTION")" == false ]]

reset_case true true already_disabled
bash "$script" > "$MOCK_OUTPUT" 2>&1
[[ "$(cat "$MOCK_EVENTS")" == swap ]]
[[ "$(cat "$MOCK_PRODUCTION")" == true ]]

reset_case false false staging_enabled
expect_failure
[[ ! -s "$MOCK_EVENTS" ]]
[[ "$(cat "$MOCK_PRODUCTION")" == false ]]

reset_case false true nonsticky
expect_failure
[[ ! -s "$MOCK_EVENTS" ]]

reset_case false true staging_failure
expect_failure
[[ ! -s "$MOCK_EVENTS" ]]
[[ "$(cat "$MOCK_PRODUCTION")" == false ]]

reset_case false true invalid_deployment
expect_failure
[[ ! -s "$MOCK_EVENTS" ]]

reset_case false true stale_deployment
expect_failure
[[ ! -s "$MOCK_EVENTS" ]]

reset_case false true set_failure
expect_failure
[[ "$(cat "$MOCK_EVENTS")" == set:true ]]
[[ "$(cat "$MOCK_PRODUCTION")" == true ]]

reset_case false true swap_failure
expect_failure
[[ "$(cat "$MOCK_EVENTS")" == $'set:true\nswap' ]]
[[ "$(cat "$MOCK_PRODUCTION")" == true ]]

reset_case false true production_failure
expect_failure
[[ "$(cat "$MOCK_EVENTS")" == $'set:true\nswap' ]]
[[ "$(cat "$MOCK_PRODUCTION")" == true ]]

echo "Swap safeguard tests passed."
