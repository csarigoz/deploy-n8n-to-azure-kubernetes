#!/bin/bash

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

# Check if namespace exists
check_namespace() {
    local ns=$1
    echo -n "Checking namespace ${ns}... "
    if kubectl get namespace "$ns" >/dev/null 2>&1; then
        echo -e "${GREEN}OK${NC}"
        return 0
    else
        echo -e "${RED}Not found${NC}"
        return 1
    fi
}

# Check if secrets exist
check_secrets() {
    local ns=$1
    echo -n "Checking required secrets... "
    if kubectl get secret n8n-secrets -n "$ns" >/dev/null 2>&1; then
        echo -e "${GREEN}OK${NC}"
        return 0
    else
        echo -e "${RED}Missing n8n-secrets${NC}"
        return 1
    fi
}

# Check if pods are running
check_pods() {
    local ns=$1
    echo "Checking pod status..."
    local pods=$(kubectl get pods -n "$ns" -l service=n8n -o jsonpath='{.items[*].status.phase}')
    if [[ -z "$pods" ]]; then
        echo -e "${RED}No n8n pods found${NC}"
        return 1
    fi
    for pod in $pods; do
        if [[ "$pod" != "Running" ]]; then
            echo -e "${RED}Pod not running (status: $pod)${NC}"
            return 1
        fi
    done
    echo -e "${GREEN}All pods running${NC}"
    return 0
}

# Check if services are exposed
check_services() {
    local ns=$1
    echo -n "Checking n8n service... "
    if kubectl get service n8n -n "$ns" >/dev/null 2>&1; then
        echo -e "${GREEN}OK${NC}"
        return 0
    else
        echo -e "${RED}Service not found${NC}"
        return 1
    fi
}

# Check if ingress is configured
check_ingress() {
    local ns=$1
    echo -n "Checking ingress... "
    if kubectl get ingress n8n-ingress -n "$ns" >/dev/null 2>&1; then
        echo -e "${GREEN}OK${NC}"
        return 0
    else
        echo -e "${RED}Ingress not found${NC}"
        return 1
    fi
}

# Check if HPA is configured
check_hpa() {
    local ns=$1
    echo -n "Checking HPA... "
    if kubectl get hpa n8n-hpa -n "$ns" >/dev/null 2>&1; then
        echo -e "${GREEN}OK${NC}"
        return 0
    else
        echo -e "${RED}HPA not found${NC}"
        return 1
    fi
}

# Check PostgreSQL
check_postgres() {
    local ns=$1
    echo "Checking PostgreSQL..."
    if ! kubectl get pod -n "$ns" -l app=postgres -o jsonpath='{.items[0].status.phase}' | grep -q "Running"; then
        echo -e "${RED}PostgreSQL pod not running${NC}"
        return 1
    fi
    echo -e "${GREEN}PostgreSQL running${NC}"
    return 0
}

# Main validation
main() {
    local ns=${1:-n8n}
    local env=${2:-prod}
    local errors=0

    echo "Validating n8n deployment in namespace: $ns (environment: $env)"
    echo "----------------------------------------"

    check_namespace "$ns" || ((errors++))
    check_secrets "$ns" || ((errors++))
    check_pods "$ns" || ((errors++))
    check_services "$ns" || ((errors++))
    check_ingress "$ns" || ((errors++))
    check_hpa "$ns" || ((errors++))
    check_postgres "$ns" || ((errors++))

    echo "----------------------------------------"
    if [ $errors -eq 0 ]; then
        echo -e "${GREEN}All checks passed successfully!${NC}"
        exit 0
    else
        echo -e "${RED}Found $errors error(s). Please check the logs above.${NC}"
        exit 1
    fi
}

# Run validation
main "$@" 