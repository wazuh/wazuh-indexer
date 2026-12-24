#!/bin/bash

set -euo pipefail

# The Content Manager runs Security Analytics actions as the user who called it,
# and those actions run further actions as that user too: each Wazuh Security
# Analytics action runs its upstream OpenSearch action, and the Security
# Analytics deletions run the cluster bulk. A group that grants an action
# without the ones it runs is refused halfway through, so a group holding an
# action must also hold each action that action runs as the user.

GROUPS_FILE="${1:-distribution/src/config/security/action_groups.wazuh.yml}"

# "<action> <action it runs as the user>"
PAIRS=(
    "cluster:admin/wazuh/securityanalytics/rule/custom/write cluster:admin/opensearch/securityanalytics/rule/write"
    "cluster:admin/wazuh/securityanalytics/rule/custom/delete cluster:admin/opensearch/securityanalytics/rule/delete"
    "cluster:admin/wazuh/securityanalytics/logtype/write cluster:admin/opensearch/securityanalytics/logtype/write"
    "cluster:admin/wazuh/securityanalytics/logtype/delete cluster:admin/opensearch/securityanalytics/logtype/delete"
    "cluster:admin/wazuh/securityanalytics/detector/write cluster:admin/opensearch/securityanalytics/detector/write"
    "cluster:admin/wazuh/securityanalytics/detector/set_enabled cluster:admin/opensearch/securityanalytics/detector/write"
    "cluster:admin/wazuh/securityanalytics/detector/delete cluster:admin/opensearch/securityanalytics/detector/delete"
    "cluster:admin/opensearch/securityanalytics/rule/delete indices:data/write/bulk"
    "cluster:admin/wazuh/securityanalytics/space/delete indices:data/write/bulk"
)

# One "<group> <action>" line per grant. The groups are matched in awk, not in yq,
# whose key lookups and "==" read the "*" of an aggregate group's name as a wildcard.
GRANTS="$(yq 'to_entries[] | .key as $group | .value.allowed_actions[] | $group + " " + .' "$GROUPS_FILE")"

fail=0

while IFS= read -r group; do
    actions="$(awk -v g="$group" '$1 == g { print $2 }' <<<"$GRANTS")"

    for pair in "${PAIRS[@]}"; do
        read -r action required_action <<<"$pair"
        if grep -qxF "$action" <<<"$actions" && ! grep -qxF "$required_action" <<<"$actions"; then
            echo "FAIL: '${group}' grants ${action} but not ${required_action}, which it runs"
            fail=1
        fi
    done
done < <(yq 'keys | .[]' "$GROUPS_FILE")

if [ "$fail" -eq 0 ]; then
    echo "OK: every action group grants the actions its actions run as the user"
fi

exit "$fail"
