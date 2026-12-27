#!/usr/bin/env bash
# Runs promtool rule tests against the rendered cert-manager PrometheusRule (#148).
set -euo pipefail
tests_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
chart_dir="$(dirname "$tests_dir")"
work_dir="$(mktemp -d)"
trap 'rm -rf "$work_dir"' EXIT
helm template monitoring "$chart_dir" -f "$chart_dir/../../values/prod/monitoring/values.yaml" \
  -s templates/cert-manager-alerts-prometheusrule.yaml |
  sed '1,/^spec:/d; s/^  //' >"$work_dir/rules.yaml"
cp "$tests_dir/cert-manager-alerts.yaml" "$work_dir/tests.yaml"
promtool test rules "$work_dir/tests.yaml"
