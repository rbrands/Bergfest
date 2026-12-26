#!/usr/bin/env bash
set -euo pipefail

: "${AZURE_RESOURCE_GROUP:?AZURE_RESOURCE_GROUP is required}"
: "${AZURE_FUNCTIONAPP_NAME:?AZURE_FUNCTIONAPP_NAME is required}"
: "${GITHUB_REPOSITORY:?GITHUB_REPOSITORY is required}"
: "${GITHUB_SHA:?GITHUB_SHA is required}"

trigger='AzureWebJobs.StravaEventTrigger.Disabled'
changed=false

report_failure() {
  local status=$?
  if (( status != 0 )) && [[ "$changed" == true ]]; then
    echo "::error::The swap may have completed and the production trigger may be disabled. Inspect both slots and the trigger setting before retrying."
  fi
}
trap report_failure EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

slot_property() {
  local slot=$1 property=$2
  local args=(--resource-group "$AZURE_RESOURCE_GROUP" --name "$AZURE_FUNCTIONAPP_NAME")
  if [[ "$slot" == staging ]]; then
    args+=(--slot staging)
  fi
  az functionapp config appsettings list "${args[@]}" \
    --query "[?name=='$trigger'] | [0].$property" --output tsv
}

check_slot() {
  local slot=$1 value sticky
  value=$(slot_property "$slot" value)
  sticky=$(slot_property "$slot" slotSetting)
  value=${value,,}
  sticky=${sticky,,}
  if [[ "$sticky" != true || ( "$value" != true && "$value" != false ) ]]; then
    echo "::error::The $slot trigger setting must exist, be slot-sticky, and be true or false." >&2
    return 1
  fi
  printf '%s\n' "$value"
}

check_http() {
  local slot=$1 hostname response
  local args=(--resource-group "$AZURE_RESOURCE_GROUP" --name "$AZURE_FUNCTIONAPP_NAME")
  if [[ "$slot" == staging ]]; then
    args+=(--slot staging)
  fi
  hostname=$(az functionapp show "${args[@]}" --query defaultHostName --output tsv)
  if [[ ! "$hostname" =~ ^[a-zA-Z0-9.-]+\.azurewebsites\.net$ ]]; then
    echo "::error::Invalid $slot hostname."
    return 1
  fi
  curl --fail --silent --show-error --retry 10 --retry-all-errors --retry-delay 5 \
    --connect-timeout 10 --max-time 30 --output /dev/null "https://$hostname/api/GetVersion"
  response=$(curl --silent --show-error --connect-timeout 10 --max-time 30 \
    --write-out $'\n%{http_code}' \
    "https://$hostname/api/StravaWebhook?hub.verify_token=invalid-workflow-check&hub.challenge=workflow-check")
  if [[ "$response" != $'Verify token doesn\x27t match.\n400' ]]; then
    echo "::error::The $slot webhook did not reject the invalid verification token as expected."
    return 1
  fi
  echo "$slot HTTP checks passed."
}

production_state=$(check_slot production)
staging_state=$(check_slot staging)
if [[ "$staging_state" != true ]]; then
  echo "::error::The staging queue trigger must be disabled before a swap."
  exit 1
fi

deployment=$(az webapp log deployment list --resource-group "$AZURE_RESOURCE_GROUP" \
  --name "$AZURE_FUNCTIONAPP_NAME" --slot staging \
  --query '[?active == `true` && status == `4`] | [0].message' --output tsv)
if ! staging_sha=$(jq -er --arg repo "$GITHUB_REPOSITORY" \
  'select(.type == "deployment" and (.repoName | ascii_downcase) == ($repo | ascii_downcase) and .slotName == "staging")
    | .sha | select(type == "string" and test("^[0-9a-f]{40}$"))' <<< "$deployment"); then
  echo "::error::Could not verify the active staging deployment revision."
  exit 1
fi
if [[ "$staging_sha" != "$GITHUB_SHA" ]]; then
  echo "::error::Staging is not deployed from this main revision. Deploy main to staging before swapping."
  exit 1
fi

check_http staging

if [[ "$production_state" == false ]]; then
  echo "Temporarily disabling the production queue trigger."
  changed=true
  az functionapp config appsettings set --resource-group "$AZURE_RESOURCE_GROUP" \
    --name "$AZURE_FUNCTIONAPP_NAME" --slot-settings "$trigger=true" --output none
  if [[ "$(check_slot production)" != true ]]; then
    echo "::error::Could not confirm the production trigger was disabled."
    exit 1
  fi
fi

changed=true
az functionapp deployment slot swap --resource-group "$AZURE_RESOURCE_GROUP" \
  --name "$AZURE_FUNCTIONAPP_NAME" --slot staging --target-slot production --output none

check_http production

if [[ "$production_state" == false ]]; then
  az functionapp config appsettings set --resource-group "$AZURE_RESOURCE_GROUP" \
    --name "$AZURE_FUNCTIONAPP_NAME" --slot-settings "$trigger=false" --output none
  if [[ "$(check_slot production)" != false ]]; then
    echo "::error::Could not confirm the production trigger was restored."
    exit 1
  fi
fi
changed=false
echo "Swap complete. The production trigger retains its original state."
