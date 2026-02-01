#!/bin/bash

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

# Default values
NAMESPACE=${1:-n8n}
DOMAIN=${2:-n8n.example.com}
EMAIL=${3:-admin@example.com}
ENVIRONMENT=${4:-prod}

# Function to check if a resource exists
resource_exists() {
    kubectl get "$1" "$2" -n "$3" >/dev/null 2>&1
}

# Function to install cert-manager if not present
install_cert_manager() {
    if ! kubectl get namespace cert-manager >/dev/null 2>&1; then
        echo "Installing cert-manager..."
        kubectl create namespace cert-manager
        helm repo add jetstack https://charts.jetstack.io
        helm repo update
        helm install cert-manager jetstack/cert-manager \
            --namespace cert-manager \
            --set installCRDs=true \
            --version v1.13.0
        
        # Wait for cert-manager to be ready
        echo "Waiting for cert-manager to be ready..."
        kubectl wait --for=condition=ready pod -l app.kubernetes.io/instance=cert-manager -n cert-manager --timeout=120s
    else
        echo "cert-manager is already installed"
    fi
}

# Function to create ClusterIssuer
create_cluster_issuer() {
    local email=$1
    
    cat <<EOF | kubectl apply -f -
apiVersion: cert-manager.io/v1
kind: ClusterIssuer
metadata:
  name: letsencrypt-prod
spec:
  acme:
    server: https://acme-v02.api.letsencrypt.org/directory
    email: ${email}
    privateKeySecretRef:
      name: letsencrypt-prod
    solvers:
    - http01:
        ingress:
          class: nginx
EOF
}

# Function to create Certificate
create_certificate() {
    local namespace=$1
    local domain=$2
    local env=$3
    
    cat <<EOF | kubectl apply -f -
apiVersion: cert-manager.io/v1
kind: Certificate
metadata:
  name: n8n-${env}-tls
  namespace: ${namespace}
spec:
  secretName: n8n-${env}-tls
  issuerRef:
    name: letsencrypt-prod
    kind: ClusterIssuer
  commonName: ${domain}
  dnsNames:
  - ${domain}
EOF
}

# Main execution
echo -e "${YELLOW}Setting up SSL certificates for ${DOMAIN}${NC}"
echo "Namespace: ${NAMESPACE}"
echo "Environment: ${ENVIRONMENT}"
echo "----------------------------------------"

# Install cert-manager
install_cert_manager

# Create ClusterIssuer
echo -e "\nCreating ClusterIssuer..."
create_cluster_issuer "${EMAIL}"

# Create Certificate
echo -e "\nCreating Certificate..."
create_certificate "${NAMESPACE}" "${DOMAIN}" "${ENVIRONMENT}"

# Wait for certificate to be ready
echo -e "\nWaiting for certificate to be issued..."
kubectl wait --for=condition=ready certificate n8n-${ENVIRONMENT}-tls -n "${NAMESPACE}" --timeout=300s

# Verify certificate status
echo -e "\nCertificate status:"
kubectl describe certificate n8n-${ENVIRONMENT}-tls -n "${NAMESPACE}"

echo -e "\n${GREEN}Certificate setup complete!${NC}"
echo "Please verify the certificate has been issued correctly."
echo -e "${YELLOW}Note: It may take a few minutes for the certificate to be fully provisioned.${NC}" 