#!/usr/bin/env bash
# Renders the chart with the prod values and checks key facts plus a snapshot.
#
# Usage:
#   tests/render.sh          # check rendered output
#   tests/render.sh --update # regenerate the snapshot
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
chart_dir="$(dirname "$script_dir")"
prod_values="$chart_dir/../../values/prod/uptime-kuma/values.yaml"
snapshot="$script_dir/snapshots/prod.yaml"

rendered="$(helm template uptime-kuma "$chart_dir" --namespace uptime-kuma -f "$prod_values" --set image.tag=fixture)"

if [[ "${1:-}" == "--update" ]]; then
  printf '%s\n' "$rendered" > "$snapshot"
  echo "updated snapshot: prod"
  exit 0
fi

status=0
doc_of() {
  awk -v kind="$1" 'BEGIN { RS = "\n---\n" } $0 ~ ("(^|\n)kind: " kind "(\n|$)") { print }' <<<"$rendered"
}
expect() {
  if ! grep -Eq -- "$3" <<<"$(doc_of "$1")"; then
    echo "FAIL: $2 (expected /$3/ in $1)"
    status=1
  fi
}

expect PersistentVolumeClaim "PVC is Longhorn" 'storageClassName: "?longhorn"?$'
expect Deployment "uses Recreate strategy" 'type: Recreate'
expect Deployment "mounts /app/data" 'mountPath: /app/data'
expect Deployment "mounts the PVC" 'persistentVolumeClaim:'
expect IngressRoute "is rendered" 'kind: IngressRoute'

# Helm 3 and 4 differ in blank lines between documents
if ! diff -uB "$snapshot" <(printf '%s\n' "$rendered"); then
  echo "snapshot mismatch (run with --update after an intentional change)"
  status=1
fi

[[ $status -eq 0 ]] && echo "all checks passed"
exit $status
