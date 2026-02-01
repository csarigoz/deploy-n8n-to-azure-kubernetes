#!/bin/bash

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

# Default values
NAMESPACE=${1:-n8n}
OUTPUT_DIR="diagnostics-$(date +%Y%m%d-%H%M%S)"

# Create output directory
mkdir -p "${OUTPUT_DIR}"

echo -e "${YELLOW}Collecting diagnostics for namespace: ${NAMESPACE}${NC}"
echo "Output directory: ${OUTPUT_DIR}"
echo "----------------------------------------"

# Function to collect resource information
collect_resource() {
    local resource=$1
    local ns=$2
    local output_file="${OUTPUT_DIR}/${resource}.yaml"
    
    echo -n "Collecting ${resource}... "
    if kubectl get "${resource}" -n "${ns}" -o yaml > "${output_file}" 2>/dev/null; then
        echo -e "${GREEN}OK${NC}"
    else
        echo -e "${RED}Failed${NC}"
        rm -f "${output_file}"
    fi
}

# Function to collect logs
collect_logs() {
    local label=$1
    local ns=$2
    local output_file="${OUTPUT_DIR}/${label}-logs.txt"
    
    echo -n "Collecting logs for ${label}... "
    if kubectl logs -l "service=${label}" -n "${ns}" --tail=1000 > "${output_file}" 2>/dev/null; then
        echo -e "${GREEN}OK${NC}"
    else
        echo -e "${RED}Failed${NC}"
        rm -f "${output_file}"
    fi
}

# Collect Kubernetes resources
echo "Collecting Kubernetes resources..."
resources=(
    "deployment"
    "pod"
    "service"
    "ingress"
    "configmap"
    "secret"
    "pvc"
    "hpa"
)

for resource in "${resources[@]}"; do
    collect_resource "${resource}" "${NAMESPACE}"
done

# Collect logs
echo -e "\nCollecting application logs..."
collect_logs "n8n" "${NAMESPACE}"
collect_logs "postgres" "${NAMESPACE}"

# Collect events
echo -e "\nCollecting events..."
kubectl get events -n "${NAMESPACE}" --sort-by='.lastTimestamp' > "${OUTPUT_DIR}/events.txt"

# Collect node information
echo -e "\nCollecting node information..."
kubectl describe nodes > "${OUTPUT_DIR}/nodes.txt"

# Collect metrics
echo -e "\nCollecting metrics..."
if kubectl top pods -n "${NAMESPACE}" > "${OUTPUT_DIR}/pod-metrics.txt" 2>/dev/null; then
    echo -e "${GREEN}Pod metrics collected${NC}"
else
    echo -e "${RED}Failed to collect pod metrics${NC}"
fi

if kubectl top nodes > "${OUTPUT_DIR}/node-metrics.txt" 2>/dev/null; then
    echo -e "${GREEN}Node metrics collected${NC}"
else
    echo -e "${RED}Failed to collect node metrics${NC}"
fi

# Collect Azure-specific information
echo -e "\nCollecting Azure information..."
if command -v az >/dev/null 2>&1; then
    echo -n "Collecting AKS cluster info... "
    if az aks list > "${OUTPUT_DIR}/aks-clusters.json" 2>/dev/null; then
        echo -e "${GREEN}OK${NC}"
    else
        echo -e "${RED}Failed${NC}"
    fi
else
    echo -e "${YELLOW}Azure CLI not found, skipping Azure-specific information${NC}"
fi

# Create summary
echo -e "\nCreating diagnostic summary..."
{
    echo "n8n Diagnostic Summary"
    echo "Generated: $(date)"
    echo "Namespace: ${NAMESPACE}"
    echo "----------------------------------------"
    echo "Pod Status:"
    kubectl get pods -n "${NAMESPACE}" -o wide
    echo "----------------------------------------"
    echo "Service Status:"
    kubectl get services -n "${NAMESPACE}"
    echo "----------------------------------------"
    echo "Recent Events:"
    kubectl get events -n "${NAMESPACE}" --sort-by='.lastTimestamp' | tail -n 10
} > "${OUTPUT_DIR}/summary.txt"

# Create archive
echo -e "\nCreating archive..."
tar -czf "${OUTPUT_DIR}.tar.gz" "${OUTPUT_DIR}"
rm -rf "${OUTPUT_DIR}"

echo -e "\n${GREEN}Diagnostics collection complete!${NC}"
echo "Archive created: ${OUTPUT_DIR}.tar.gz"
echo -e "${YELLOW}Please include this file when reporting issues.${NC}" 