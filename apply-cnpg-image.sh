#!/usr/bin/env bash
#
# Build and apply the CloudNativePG-compatible Postgres image that ships the Bulgarian
# ispell FTS dictionaries, then create the ispell-backed `bulgarian` text-search config
# and rebuild stored search vectors.
#
# Prereqs:
#   - docker (logged in to the target registry; ghcr package must be public or pullable)
#   - kubectl with KUBECONFIG pointing at the target cluster
#   - permission to push to $IMAGE
#
# Env overrides:
#   REGISTRY (default ghcr.io/brighterproject)  IMAGE  TAG (default 16)
#   NAMESPACE (default brighter)  CLUSTER (default brighter-db)  DB (default brighter)
#
# NOTE: For a single-instance cluster, changing imageName restarts the primary — expect a
# brief (~30-60s) write outage. For durability, also set postgresql.imageName in the Helm
# values (brighter-k8s) so a future `helm upgrade` does not revert the imageName.
set -euo pipefail

REGISTRY="${REGISTRY:-ghcr.io/brighterproject}"
IMAGE="${IMAGE:-$REGISTRY/brighter-postgres-cnpg}"
TAG="${TAG:-16}"
NAMESPACE="${NAMESPACE:-brighter}"
CLUSTER="${CLUSTER:-brighter-db}"
DB="${DB:-brighter}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FULL_IMAGE="$IMAGE:$TAG"

echo ">> Building $FULL_IMAGE (CNPG base + Bulgarian FTS dictionaries)"
docker build -f "$SCRIPT_DIR/Dockerfile.cnpg" -t "$FULL_IMAGE" "$SCRIPT_DIR"

echo ">> Pushing $FULL_IMAGE"
docker push "$FULL_IMAGE"

echo ">> Pointing CloudNativePG cluster '$CLUSTER' (ns '$NAMESPACE') at $FULL_IMAGE"
echo "   (single-instance clusters restart the primary — brief write downtime)"
kubectl patch cluster "$CLUSTER" -n "$NAMESPACE" --type merge \
    -p "{\"spec\":{\"imageName\":\"$FULL_IMAGE\"}}"

echo ">> Waiting for the cluster to return to a healthy state..."
kubectl wait --for=condition=Ready "cluster/$CLUSTER" -n "$NAMESPACE" --timeout=300s 2>/dev/null || true
for _ in $(seq 1 60); do
    phase="$(kubectl get cluster "$CLUSTER" -n "$NAMESPACE" -o jsonpath='{.status.phase}' 2>/dev/null || true)"
    echo "   phase: ${phase:-<unknown>}"
    [ "$phase" = "Cluster in healthy state" ] && break
    sleep 5
done

PRIMARY="$(kubectl get cluster "$CLUSTER" -n "$NAMESPACE" -o jsonpath='{.status.currentPrimary}')"
echo ">> Primary pod: $PRIMARY"

echo ">> Verifying dictionary files are present in the running image"
kubectl exec -n "$NAMESPACE" "$PRIMARY" -c postgres -- \
    sh -c 'ls -1 "$(pg_config --sharedir)"/tsearch_data/ | grep -E "bg_bg|bulgarian"'

echo ">> Creating ispell-backed 'bulgarian' config and rebuilding vectors"
kubectl exec -n "$NAMESPACE" -i "$PRIMARY" -c postgres -- \
    psql -U postgres -d "$DB" -v ON_ERROR_STOP=1 < "$SCRIPT_DIR/bulgarian-fts-reconcile.sql"

echo ">> Verifying config exists"
kubectl exec -n "$NAMESPACE" "$PRIMARY" -c postgres -- \
    psql -U postgres -d "$DB" -c \
    "SELECT cfgname FROM pg_ts_config WHERE cfgname = 'bulgarian';"

echo ">> Done. 'bulgarian' FTS now backed by the ispell dictionary."
