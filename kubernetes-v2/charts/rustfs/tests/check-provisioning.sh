#!/usr/bin/env bash
# Asserts provisioning invariants (hook, one entry per bucket, never deletes) independent of the snapshot.
set -euo pipefail
chart_dir="$(dirname "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)")"
out="$(helm template t "$chart_dir" -f "$chart_dir/tests/fixtures/provisioning.yaml")"
job="$(awk '/^kind: Job/{f=1} f' <<<"$out" | awk 'NR>1 && /^---/{exit} {print}')"
fail() { echo "FAIL: $1"; exit 1; }
[[ -n "$job" ]] || fail "no Job rendered"
grep -q 'argocd.argoproj.io/hook: PostSync' <<<"$job" || fail "missing PostSync hook"
grep -q 'image: rustfs/rc:v' <<<"$job" || fail "provisioning image is not rustfs/rc"
if grep -Eqi 'minio|\bmc\b' <<<"$job"; then fail "minio mc referenced"; fi
if grep -Eqi 'rc (rb|rm)|admin (user|policy|group) (rm|remove|delete)|admin user disable|--force' <<<"$job"; then fail "delete command present"; fi
for b in alpha beta; do
  [[ "$(grep -c "^ *provision $b " <<<"$job")" == 1 ]] || fail "expected exactly one entry for $b"
done
if helm template t "$chart_dir" | grep -q 'kind: Job'; then fail "job rendered with no buckets"; fi
echo "provisioning checks pass"
