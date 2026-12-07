#!/usr/bin/env bash
# Asserts the PrometheusRule alert names, labels (exactly severity+app), severities and durations (#63).
set -euo pipefail
chart_dir="$(dirname "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)")"
rule="$(helm template t "$chart_dir" -s templates/prometheusrule.yaml)"
actual="$(awk '
  /- alert:/ { name=$3 }
  /^ +for:/ { dur=$2 }
  /^ +labels:/ { inl=1; labels=""; next }
  /^ +annotations:/ { inl=0; print name " for=" dur " labels=" labels }
  inl { gsub(/^ +/, ""); labels = labels (labels ? "," : "") $0 }
' <<<"$rule" | sed 's/: /=/g')"
expected="RustFSDown for=5m labels=severity=critical,app=rustfs
RustFSVolumeFillingUp for=15m labels=severity=warning,app=rustfs"
if [[ "$actual" != "$expected" ]]; then
  echo "FAIL: alerts differ"
  echo "expected:"; echo "$expected"
  echo "actual:"; echo "$actual"
  exit 1
fi
echo "alert checks pass"
