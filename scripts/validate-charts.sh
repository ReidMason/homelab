#!/usr/bin/env bash
set -uo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)/kubernetes-v2"
failed=0

grep -rhoE 'repository: *"?https?://[^"[:space:]]+' "$root"/charts/*/Chart.yaml | sed -E 's/repository: *"?//' | sort -u |
  while read -r url; do helm repo add "r-$(echo "$url" | cksum | cut -d' ' -f1)" "$url" >/dev/null; done

for deploy in "$root"/values/*/*/deploy.yaml; do
  app_dir="$(dirname "$deploy")"
  app="$(basename "$app_dir")"
  env="$(basename "$(dirname "$app_dir")")"
  chart="$(sed -n 's/^chart: *//p' "$deploy")"
  chart_dir="$root/charts/${chart:-$app}"

  built=0
  for attempt in 1 2 3; do
    helm dependency build "$chart_dir" >/tmp/helm-deps.out 2>&1 && { built=1; break; }
    sleep $((attempt * 5))
  done
  if [[ $built -eq 0 ]]; then echo "FAIL $env/$app: dependency build"; cat /tmp/helm-deps.out; failed=1; continue; fi

  values=(-f "$chart_dir/values.yaml")
  [[ -f "$app_dir/values.yaml" ]] && values+=(-f "$app_dir/values.yaml")

  if helm template "$app" "$chart_dir" -n "$app" "${values[@]}" 2>/tmp/helm.err \
     | kubeconform -strict -ignore-missing-schemas -skip ExternalSecret -summary \
         -schema-location default \
         -schema-location 'https://raw.githubusercontent.com/datreeio/CRDs-catalog/main/{{.Group}}/{{.ResourceKind}}_{{.ResourceAPIVersion}}.json' \
         >/tmp/kubeconform.out 2>&1 && [[ ! -s /tmp/helm.err ]]; then
    echo "ok   $env/$app"
  else
    echo "FAIL $env/$app"; cat /tmp/helm.err /tmp/kubeconform.out; failed=1
  fi
done

exit $failed
