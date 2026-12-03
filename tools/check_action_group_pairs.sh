#!/bin/bash

set -euo pipefail

# The Content Manager runs Security Analytics actions as the user who called it,
# and each Wazuh Security Analytics action runs its upstream OpenSearch action
# as that user too. A group that grants the first without the second is refused
# halfway through, so a group holding a Wazuh action must also hold the upstream
# action it runs. A group whose Content Manager action writes content must also
# hold the cluster bulk action: the space hash update after the write is a bulk.

GROUPS_FILE="${1:-distribution/src/config/security/action_groups.wazuh.yml}"
BULK_ACTION="indices:data/write/bulk"

# "<Wazuh action> <upstream action it runs>"
PAIRS=(
    "cluster:admin/wazuh/securityanalytics/rule/custom/write cluster:admin/opensearch/securityanalytics/rule/write"
    "cluster:admin/wazuh/securityanalytics/rule/custom/delete cluster:admin/opensearch/securityanalytics/rule/delete"
    "cluster:admin/wazuh/securityanalytics/logtype/write cluster:admin/opensearch/securityanalytics/logtype/write"
    "cluster:admin/wazuh/securityanalytics/logtype/delete cluster:admin/opensearch/securityanalytics/logtype/delete"
    "cluster:admin/wazuh/securityanalytics/detector/write cluster:admin/opensearch/securityanalytics/detector/write"
    "cluster:admin/wazuh/securityanalytics/detector/set_enabled cluster:admin/opensearch/securityanalytics/detector/write"
    "cluster:admin/wazuh/securityanalytics/detector/delete cluster:admin/opensearch/securityanalytics/detector/delete"
)

# Content Manager actions that write content and then update the space hash.
WRITE_ACTIONS='^cluster:admin/content_manager/((integration|decoder|rule|kvdb|filter)/(create|update|delete)|promote/create|policy/update|space/delete)$'

# One "<group> <action>" line per grant. The groups are matched in awk, not in yq,
# whose key lookups and "==" read the "*" of an aggregate group's name as a wildcard.
GRANTS="$(yq 'to_entries[] | .key as $group | .value.allowed_actions[] | $group + " " + .' "$GROUPS_FILE")"

fail=0

while IFS= read -r group; do
    actions="$(awk -v g="$group" '$1 == g { print $2 }' <<<"$GRANTS")"

    for pair in "${PAIRS[@]}"; do
        read -r wazuh_action upstream_action <<<"$pair"
        if grep -qxF "$wazuh_action" <<<"$actions" && ! grep -qxF "$upstream_action" <<<"$actions"; then
            echo "FAIL: '${group}' grants ${wazuh_action} but not ${upstream_action}, which it runs"
            fail=1
        fi
    done

    if grep -qE "$WRITE_ACTIONS" <<<"$actions" && ! grep -qxF "$BULK_ACTION" <<<"$actions"; then
        echo "FAIL: '${group}' writes content but does not grant ${BULK_ACTION}"
        fail=1
    fi
done < <(yq 'keys | .[]' "$GROUPS_FILE")

if [ "$fail" -eq 0 ]; then
    echo "OK: every action group grants the upstream actions and the bulk its actions run"
fi

exit "$fail"
