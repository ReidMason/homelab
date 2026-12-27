#!/usr/bin/env bash
# Renders the chart with the prod values and checks key facts plus a snapshot.
#
# Usage:
#   tests/render.sh          # check rendered output
#   tests/render.sh --update # regenerate the snapshot
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
chart_dir="$(dirname "$script_dir")"
prod_values="$chart_dir/../../values/prod/plex/values.yaml"
snapshot="$script_dir/snapshots/prod.yaml"

rendered="$(helm template plex "$chart_dir" --namespace plex -f "$prod_values" --set image.tag=fixture)"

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
reject() {
  if grep -Eq -- "$3" <<<"$(doc_of "$1")"; then
    echo "FAIL: $2 (unexpected /$3/ in $1)"
    status=1
  fi
}

expect Deployment "runs one replica in prod" 'replicas: 1$'
expect Deployment "uses Recreate strategy" 'type: Recreate'
expect Deployment "uses the Plex image" 'image: plexinc/pms-docker:fixture$'
reject Deployment "does not use hostNetwork" 'hostNetwork'
reject Deployment "has no affinity" 'affinity:'
reject Deployment "has no nodeSelector" 'nodeSelector:'
reject Deployment "has no nodeName" 'nodeName:'
expect Deployment "sets timezone" 'name: TZ'
expect Deployment "runs as uid 1000" 'name: PLEX_UID'
expect Deployment "mounts /config" 'mountPath: /config'
expect Deployment "mounts media at /data" 'mountPath: /data'
expect Deployment "media is read-only" 'readOnly: true'
expect Deployment "media comes from fern NFS" 'server: fern\.internal'
expect Deployment "media NFS path" 'path: /mnt/user/Plex'
expect Deployment "mounts /transcode" 'mountPath: /transcode'
expect Deployment "transcode is an emptyDir" 'emptyDir:'
expect Deployment "transcode is capped at 20Gi" 'sizeLimit: 20Gi$'
expect Deployment "sets umask" 'name: UMASK'
expect Deployment "umask is 000" 'value: "000"'
expect Deployment "allows LAN network" 'name: ALLOWED_NETWORKS'
expect Deployment "allowed network is the LAN" 'value: "10\.128\.20\.0/24"'
reject Deployment "has no liveness probe" 'livenessProbe'
expect Deployment "has a readiness probe" 'readinessProbe'
expect Deployment "cpu request 2" 'cpu: "?2"?$'
expect Deployment "cpu limit 6" 'cpu: "?6"?$'
expect Deployment "memory request 1Gi" 'memory: 1Gi$'
expect Deployment "memory limit 6Gi" 'memory: 6Gi$'
expect Deployment "exposes 32400" 'containerPort: 32400'

expect PersistentVolumeClaim "PVC is Longhorn" 'storageClassName: "?longhorn"?$'
expect PersistentVolumeClaim "PVC is 50Gi" 'storage: 50Gi$'
expect PersistentVolumeClaim "PVC is RWO" 'ReadWriteOnce'

expect Service "is a LoadBalancer" 'type: LoadBalancer'
expect Service "has the reserved IP" 'loadBalancerIP: "?10\.128\.20\.67"?$'
expect Service "preserves client IPs" 'externalTrafficPolicy: Local'
expect Service "exposes 32400" 'port: 32400'
if [[ "$(grep -c -- '- name:' <<<"$(doc_of Service)")" -ne 1 ]]; then
  echo "FAIL: Service should expose exactly one port"
  status=1
fi

# Helm 3 and 4 differ in blank lines between documents
if ! diff -uB "$snapshot" <(printf '%s\n' "$rendered"); then
  echo "snapshot mismatch (run with --update after an intentional change)"
  status=1
fi

[[ $status -eq 0 ]] && echo "all checks passed"
exit $status
