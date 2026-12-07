#!/usr/bin/env bash
# Asserts provisioning invariants (hook, one entry per database, never drops) independent of the snapshot.
set -euo pipefail
chart_dir="$(dirname "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)")"
out="$(helm template t "$chart_dir" -f "$chart_dir/tests/fixtures/provisioning.yaml")"
job="$(awk '/^kind: Job/{f=1} f' <<<"$out" | awk 'NR>1 && /^---/{exit} {print}')"
fail() { echo "FAIL: $1"; exit 1; }
[[ -n "$job" ]] || fail "no Job rendered"
grep -q 'argocd.argoproj.io/hook: PostSync' <<<"$job" || fail "missing PostSync hook"
if grep -Eqi 'drop (database|role|user)' <<<"$job"; then fail "drop statement present"; fi
for d in alpha beta; do
  [[ "$(grep -c "^ *provision $d " <<<"$job")" == 1 ]] || fail "expected exactly one entry for $d"
  grep -q "name: postgres-db-$d" <<<"$out" || fail "missing ExternalSecret for $d"
done
if helm template t "$chart_dir" -f "$chart_dir/tests/fixtures/default.yaml" | grep -q 'kind: Job'; then fail "job rendered with no databases"; fi
echo "provisioning checks pass"
