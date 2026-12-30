#!/usr/bin/env bash
# Makes Argo CD read the repository again, then waits until every Application is
# synced and healthy.
set -euo pipefail

argo() { kubectl --context "kind-${CLUSTER}" -n argocd "$@"; }

# Argo CD removes the annotation when the refresh finishes.
refresh() {
  argo annotate applications "$@" argocd.argoproj.io/refresh=hard --overwrite >/dev/null
  for _ in $(seq 60); do
    argo get applications -o jsonpath='{.items[*].metadata.annotations}' |
      grep -q 'argocd.argoproj.io/refresh' || return 0
    sleep 2
  done
  echo "Argo CD didn't finish refreshing the applications." >&2
  return 1
}

# Root first, because it creates and removes the other Applications.
# Retry, because the first read can fail with "connection refused" while the cluster
# still routes to the git server pod that was just replaced. Argo CD wouldn't try
# again by itself for about three minutes.
for attempt in $(seq 10); do
  refresh root
  if argo wait application/root --for=jsonpath='{.status.sync.status}'=Synced --timeout=15s 2>/dev/null; then
    break
  fi
  if [ "$attempt" = 10 ]; then
    echo "The root application didn't sync:" >&2
    argo get application root -o jsonpath='{.status.conditions[*].message}{"\n"}' >&2
    exit 1
  fi
done
refresh --all

echo "Waiting for the applications. The first run pulls images and can take several minutes."
argo wait applications --all --for=jsonpath='{.status.sync.status}'=Synced --timeout="$APP_TIMEOUT"
argo wait applications --all --for=jsonpath='{.status.health.status}'=Healthy --timeout="$APP_TIMEOUT"
