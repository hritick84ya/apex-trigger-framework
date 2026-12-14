#!/usr/bin/env bash
# Deploys the framework and both example handlers, runs the tests, gives you the admin
# permission set, backfills the example roll-up and (optionally) schedules hourly retries.
# Usage: scripts/setup.sh <org-alias> [--schedule-retries]
set -euo pipefail

ORG="${1:?Usage: scripts/setup.sh <org-alias> [--schedule-retries]}"

echo "==> Deploying and running the framework tests"
sf project deploy start --target-org "$ORG" --source-dir force-app \
  --test-level RunSpecifiedTests --tests TriggerFrameworkTests --tests ExampleHandlersTests --wait 30

echo "==> Assigning Trigger Framework Admin to you"
sf org assign permset --target-org "$ORG" --name Trigger_Framework_Admin || true

echo "==> Backfilling Account.Open_Pipeline__c (example roll-up)"
TMP=$(mktemp)
echo "OpportunityHandler.recalculate(new Map<Id, Account>([SELECT Id FROM Account LIMIT 2000]).keySet());" > "$TMP"
sf apex run --target-org "$ORG" --file "$TMP" > /dev/null
rm -f "$TMP"

if [[ "${2:-}" == "--schedule-retries" ]]; then
  echo "==> Scheduling TriggerRetryJob hourly"
  TMP=$(mktemp)
  echo "System.schedule('Trigger framework retries', '0 0 * * * ?', new TriggerRetryScheduler());" > "$TMP"
  sf apex run --target-org "$ORG" --file "$TMP" > /dev/null
  rm -f "$TMP"
fi

echo
echo "Done. Open the Trigger Error Logs tab to see failures; add handlers with Trigger_Handler__mdt (see docs/adding-a-handler.md)."
