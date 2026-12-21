#!/usr/bin/env bash
# Build the images and run the app on a local kind cluster.
set -euo pipefail
cd "$(dirname "$0")/.."
NS=three-tier-app
kind get clusters | grep -qx devsecops || kind create cluster --name devsecops
kubectl config use-context kind-devsecops
for app in backend frontend; do
  image="ghcr.io/shashank-y59/three-tier-$app:1.0.0"
  docker build -t "$image" "apps/$app"
  kind load docker-image "$image" --name devsecops
done
kubectl create namespace $NS --dry-run=client -o yaml | kubectl apply -f -
# Created once: PostgreSQL keeps the first password in its volume.
kubectl -n $NS get secret db-credentials >/dev/null 2>&1 ||
  kubectl -n $NS create secret generic db-credentials --from-literal=password="$(openssl rand -hex 16)"
kubectl -n $NS create configmap db-init --from-file=apps/database/init.sql --dry-run=client -o yaml | kubectl apply -f -
kubectl apply -f deploy/k8s-3tier.yaml
# Same image tag each time, so restart to pick up rebuilt images.
kubectl -n $NS rollout restart deployment/backend deployment/frontend
kubectl -n $NS rollout status statefulset/postgres --timeout=180s
kubectl -n $NS rollout status deployment/backend --timeout=180s
kubectl -n $NS rollout status deployment/frontend --timeout=180s
echo "Run: kubectl -n $NS port-forward svc/frontend-service 8080:8080"
