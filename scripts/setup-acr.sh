#!/bin/bash

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

# Default values
RESOURCE_GROUP=${1:-""}
LOCATION=${2:-""}
ACR_NAME=${3:-""}
AKS_CLUSTER_NAME=${4:-""}

# Validate input
if [ -z "$RESOURCE_GROUP" ] || [ -z "$LOCATION" ] || [ -z "$ACR_NAME" ] || [ -z "$AKS_CLUSTER_NAME" ]; then
    echo -e "${RED}Error: Missing required parameters${NC}"
    echo "Usage: $0 <resource-group> <location> <acr-name> <aks-cluster-name>"
    exit 1
fi

# Function to check if a resource exists
resource_exists() {
    az resource show --resource-group "$1" --name "$2" --resource-type "$3" &> /dev/null
}

echo -e "${YELLOW}Setting up Azure Container Registry...${NC}"
echo "Resource Group: $RESOURCE_GROUP"
echo "Location: $LOCATION"
echo "ACR Name: $ACR_NAME"
echo "AKS Cluster: $AKS_CLUSTER_NAME"
echo "----------------------------------------"

# Create ACR if it doesn't exist
if ! resource_exists "$RESOURCE_GROUP" "$ACR_NAME" "Microsoft.ContainerRegistry/registries"; then
    echo "Creating Azure Container Registry..."
    az acr create \
        --resource-group "$RESOURCE_GROUP" \
        --name "$ACR_NAME" \
        --sku Standard \
        --admin-enabled true

    if [ $? -ne 0 ]; then
        echo -e "${RED}Failed to create ACR${NC}"
        exit 1
    fi
    echo -e "${GREEN}ACR created successfully${NC}"
else
    echo -e "${YELLOW}ACR already exists${NC}"
fi

# Get AKS credentials
echo -e "\nGetting AKS credentials..."
az aks get-credentials --resource-group "$RESOURCE_GROUP" --name "$AKS_CLUSTER_NAME"

# Attach ACR to AKS
echo -e "\nAttaching ACR to AKS..."
az aks update \
    --name "$AKS_CLUSTER_NAME" \
    --resource-group "$RESOURCE_GROUP" \
    --attach-acr "$ACR_NAME"

if [ $? -ne 0 ]; then
    echo -e "${RED}Failed to attach ACR to AKS${NC}"
    exit 1
fi

# Get ACR login server
ACR_LOGIN_SERVER=$(az acr show --name "$ACR_NAME" --resource-group "$RESOURCE_GROUP" --query loginServer -o tsv)

# Enable vulnerability scanning
echo -e "\nEnabling vulnerability scanning..."
az acr security enable \
    --name "$ACR_NAME" \
    --resource-group "$RESOURCE_GROUP"

echo -e "\n${GREEN}Setup complete!${NC}"
echo "ACR Login Server: $ACR_LOGIN_SERVER"
echo -e "\nYou can now use the following image naming convention:"
echo -e "${YELLOW}$ACR_LOGIN_SERVER/n8n:version${NC}"

# Print verification commands
echo -e "\nTo verify the setup, run:"
echo "1. Test ACR access:"
echo "   az acr login --name $ACR_NAME"
echo "2. Test AKS access to ACR:"
echo "   kubectl run nginx --image=$ACR_LOGIN_SERVER/nginx:latest" 