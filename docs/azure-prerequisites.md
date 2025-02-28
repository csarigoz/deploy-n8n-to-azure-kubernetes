# Azure Prerequisites for n8n Deployment

This guide covers the necessary Azure resources and configurations required before deploying n8n.

## Required Azure Resources

1. **Azure Kubernetes Service (AKS)**
   - Minimum node pool configuration:
     ```
     VM Size: Standard_D4s_v3 (4 vCPU, 16 GB memory)
     Node Count: 2-3 nodes
     OS Disk Size: 128 GB
     ```
   - Enable autoscaling (recommended)
   - Enable monitoring

2. **Azure Container Registry (ACR)**
   - SKU: Standard or Premium (based on needs)
   - Features to enable:
     - Admin user (temporary, for testing)
     - Content trust (recommended)
     - Vulnerability scanning
   - Integration with AKS:
     ```bash
     # Attach ACR to AKS
     az aks update -n myAKSCluster -g myResourceGroup --attach-acr myACRRegistry
     
     # Or grant AKS identity ACR pull access
     az role assignment create \
       --role AcrPull \
       --assignee $AKS_MANAGED_IDENTITY_ID \
       --scope $ACR_REGISTRY_ID
     ```
   - Image naming convention:
     ```
     myacr.azurecr.io/n8n:version
     ```

3. **Azure Storage Account**
   - SKU: Standard_LRS
   - Enable blob and file services
   - Configure firewall rules

4. **Azure Database for PostgreSQL** (optional)
   - SKU: General Purpose
   - Storage: Min 32 GB
   - Backup retention: 7 days

## Network Configuration

1. **Virtual Network**
   ```
   Address space: 10.0.0.0/16 (or your preferred CIDR)
   Subnets:
   - AKS: 10.0.0.0/22
   - DB: 10.0.4.0/24
   ```

2. **Network Security Groups**
   - Allow HTTPS (443) inbound
   - Allow PostgreSQL (5432) between subnets
   - Configure according to your security requirements

## Identity and Access Management

1. **Required Roles**
   ```
   - Azure Kubernetes Service Cluster Admin Role
   - Network Contributor
   - Storage Blob Data Contributor
   - AcrPull role for AKS managed identity
   ```

2. **Service Principal**
   - Create for AKS cluster
   - Assign necessary roles
   - Store credentials securely

## DNS Configuration

1. **Azure DNS Zone** (recommended)
   - Configure for your domain
   - Set up NS records with registrar

2. **SSL/TLS Certificates**
   - Use cert-manager (automated)
   - Or provide your own certificates

## Monitoring Setup

1. **Azure Monitor**
   - Enable container insights
   - Configure log analytics workspace
   - Set up alerts

2. **Application Insights**
   - Create instance
   - Configure sampling
   - Set up availability tests

## Cost Considerations

Estimated monthly costs (may vary by region and usage):
- AKS: $200-400
- ACR: $30-50 (Standard tier)
- Storage: $20-50
- Database: $100-200
- Monitoring: $30-50

## Pre-deployment Checklist

- [ ] AKS cluster created and running
- [ ] ACR created and connected to AKS
- [ ] Network security configured
- [ ] Storage account created
- [ ] DNS zones configured
- [ ] SSL certificates ready
- [ ] Monitoring enabled
- [ ] IAM roles assigned
- [ ] Costs reviewed and approved

## Next Steps

After completing these prerequisites:
1. Follow the main deployment guide
2. Configure environment-specific settings
3. Set up monitoring and alerts
4. Test the deployment
5. Configure backup and disaster recovery 