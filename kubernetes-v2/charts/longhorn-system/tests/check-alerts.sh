#!/usr/bin/env bash
# Checks Prometheus selects the monitoring resources and unit-tests the alert rules with promtool (#131).
set -euo pipefail
tests_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
chart_dir="$(dirname "$tests_dir")"
work_dir="$(mktemp -d)"
trap 'rm -rf "$work_dir"' EXIT

render() {
  helm template t "$chart_dir" --set homelab.metrics.enabled=true -s "templates/$1"
}

for template in servicemonitor.yaml prometheusrule.yaml; do
  render "$template" >"$work_dir/$template"
  if ! grep -q '^    release: monitoring$' "$work_dir/$template"; then
    echo "FAIL: $template lacks the release: monitoring label"
    exit 1
  fi
done

sed '1,/^spec:$/d; s/^  //' "$work_dir/prometheusrule.yaml" >"$work_dir/rules.yaml"
cp "$tests_dir/alerts.test.yaml" "$work_dir/"
promtool check rules "$work_dir/rules.yaml"
promtool test rules "$work_dir/alerts.test.yaml"
echo "alert checks pass"
