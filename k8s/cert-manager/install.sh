#!/usr/bin/env bash
# Instala o cert-manager e o webhook do DuckDNS no minikube (idempotente: pode rodar de novo).
#
#   ./k8s/cert-manager/install.sh
#
# Pré-requisito: Secret duckdns-token no namespace infra (ver ../duckdns-updater.yaml).
# O script copia esse Secret para o namespace cert-manager, onde o webhook o lê.
set -euo pipefail
cd "$(dirname "$0")"

CERT_MANAGER_VERSION=v1.21.3
WEBHOOK_CHART_VERSION=2.0.0

# 1. cert-manager (controller, cainjector e webhook de validação + CRDs)
#    --dns01-recursive-nameservers: antes de avisar o Let's Encrypt, o cert-manager confere se o
#    TXT já aparece no DNS. Consultar direto 1.1.1.1/8.8.8.8 evita cache e bloqueios do DNS local.
helm upgrade --install cert-manager oci://quay.io/jetstack/charts/cert-manager \
  --version "$CERT_MANAGER_VERSION" \
  --namespace cert-manager --create-namespace \
  --set crds.enabled=true \
  --set 'extraArgs={--dns01-recursive-nameservers-only,--dns01-recursive-nameservers=1.1.1.1:53\,8.8.8.8:53}' \
  --wait

# 2. Token do DuckDNS no namespace cert-manager (cópia do Secret do namespace infra, sem exibir o valor)
kubectl -n infra get secret duckdns-token -o go-template='{{index .data "token" | base64decode}}' \
  | kubectl -n cert-manager create secret generic duckdns-token --from-file=token=/dev/stdin \
      --dry-run=client -o yaml \
  | kubectl apply -f -

# 3. Webhook do DuckDNS: cria o TXT _acme-challenge.<dominio> pela API do DuckDNS
helm upgrade --install cert-manager-webhook-duckdns \
  oci://ghcr.io/cobexer/charts/cert-manager-webhook-duckdns \
  --version "$WEBHOOK_CHART_VERSION" \
  --namespace cert-manager \
  -f values-duckdns-webhook.yaml \
  --wait

# 4. Emissores (staging e produção do Let's Encrypt)
kubectl apply -f cluster-issuers.yaml
