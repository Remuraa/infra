#!/usr/bin/env bash
# Aplica values.yaml no kube-prometheus-stack já instalado (release "monitoring").
# A versão do chart fica fixa: subir de versão é uma decisão à parte.
set -euo pipefail
cd "$(dirname "$0")"

CHART_VERSION=94.2.1

# Secret grafana-admin (usuário/senha de admin), criado uma vez só:
# - se já existe, fica como está;
# - senão, copia do Secret que o chart gerou na instalação (monitoring-grafana), sem exibir o valor;
# - se nenhum existe (cluster novo), gera uma senha aleatória.
if ! kubectl -n monitoring get secret grafana-admin >/dev/null 2>&1; then
  if kubectl -n monitoring get secret monitoring-grafana >/dev/null 2>&1; then
    kubectl -n monitoring get secret monitoring-grafana -o json \
      | python3 -c 'import sys,json; s=json.load(sys.stdin); print(json.dumps({"apiVersion":"v1","kind":"Secret","type":"Opaque","metadata":{"name":"grafana-admin","namespace":"monitoring"},"data":{k:s["data"][k] for k in ("admin-user","admin-password")}}))' \
      | kubectl apply -f -
  else
    kubectl create namespace monitoring --dry-run=client -o yaml | kubectl apply -f -
    kubectl -n monitoring create secret generic grafana-admin \
      --from-literal=admin-user=admin --from-literal=admin-password="$(openssl rand -base64 24)"
  fi
fi

helm repo add prometheus-community https://prometheus-community.github.io/helm-charts >/dev/null 2>&1 || true
helm upgrade --install monitoring prometheus-community/kube-prometheus-stack \
  --version "$CHART_VERSION" \
  --namespace monitoring --create-namespace \
  -f values.yaml \
  --wait

kubectl apply -f grafana-route.yaml
