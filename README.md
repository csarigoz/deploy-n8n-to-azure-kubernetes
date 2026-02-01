# n8n on Azure Kubernetes Service (AKS)

This repository contains Kubernetes manifests and instructions for deploying n8n workflow automation tool on Azure Kubernetes Service (AKS) with scalability and high availability features.

## Features

- **Queue Mode Architecture**: Separate main and worker instances for improved scalability
- **High Availability**: Pod Disruption Budgets and graceful shutdown handling
- **Horizontal Pod Autoscaling**: Automatically scale based on CPU and memory usage
- **Persistent Storage**: Azure managed disks for PostgreSQL, Redis, and n8n data
- **TLS/SSL**: Automatic certificate management with cert-manager
- **Monitoring**: Built-in resource monitoring and diagnostics
- **Backup and Recovery**: Automated backup procedures for all components

## Prerequisites

- Azure subscription
- Azure CLI installed and configured
- kubectl installed and configured
- Helm installed (for cert-manager and nginx-ingress)
- A domain name and ability to configure DNS records

## Architecture

The deployment consists of:

### Core Components
- **n8n Main Instance**: Handles API requests, UI, and workflow triggers
- **n8n Worker Instances**: Process workflow executions
- **PostgreSQL**: Database for persistence
- **Redis**: Message broker for queue mode
- **Nginx Ingress Controller**: For routing
- **Cert-Manager**: For SSL/TLS certificates

### High Availability Features
- **Pod Disruption Budgets**: Ensure minimum availability during maintenance
- **Graceful Shutdown**: Allow workflows to complete before pod termination
- **Horizontal Pod Autoscaling**: Scale based on load
- **Persistent Volumes**: For data durability

## Queue Mode Configuration

The deployment uses n8n's queue mode for improved scalability and performance:

```yaml
# Main instance
- name: EXECUTIONS_MODE
  value: "queue"
- name: QUEUE_BULL_REDIS_HOST
  value: redis.n8n.svc.cluster.local
- name: QUEUE_BULL_REDIS_PORT
  value: "6379"
- name: N8N_GRACEFUL_SHUTDOWN_TIMEOUT
  value: "60"

# Worker instance
command: ["/bin/sh"]
args:
- -c
- |
  mkdir -p /home/node/.n8n/binaryData/workflows && \
  sleep 5 && \
  n8n worker
```

## High Availability Configuration

To ensure high availability and proper handling of pod terminations:

### Pod Disruption Budgets
```yaml
# Main instance PDB
apiVersion: policy/v1
kind: PodDisruptionBudget
metadata:
  name: n8n-main-pdb
  namespace: n8n
spec:
  minAvailable: 1
  selector:
    matchLabels:
      app: n8n-main

# Worker instance PDB
apiVersion: policy/v1
kind: PodDisruptionBudget
metadata:
  name: n8n-worker-pdb
  namespace: n8n
spec:
  minAvailable: 1
  selector:
    matchLabels:
      app: n8n-worker
```

### Graceful Shutdown
```yaml
# Environment variable in both main and worker deployments
- name: N8N_GRACEFUL_SHUTDOWN_TIMEOUT
  value: "60"  # 60 seconds to complete in-progress workflows

# Pod specification
terminationGracePeriodSeconds: 90  # Should be longer than the graceful shutdown timeout
```

## Available Scripts

The repository includes several utility scripts to help with deployment and maintenance:

1. `scripts/generate-secrets.sh`
   - Generates necessary Kubernetes secrets for n8n, PostgreSQL, and Redis
   - Creates random passwords and encryption keys
   - Outputs secrets in a format ready for kubectl apply

2. `scripts/setup-certificates.sh <namespace> <domain> <email> <environment>`
   - Sets up SSL/TLS certificates using cert-manager
   - Installs cert-manager if not present
   - Creates Let's Encrypt ClusterIssuer
   - Generates certificates for your domain

3. `scripts/validate-deployment.sh <namespace> <environment>`
   - Validates the n8n deployment
   - Checks all required resources
   - Verifies pod status and configurations
   - Reports any issues found

4. `scripts/collect-diagnostics.sh <namespace>`
   - Collects diagnostic information for troubleshooting
   - Gathers logs, events, and resource configurations
   - Creates a compressed archive of all diagnostics

5. `scripts/backup-db.sh <namespace>`
   - Creates a backup of the PostgreSQL database
   - Compresses and stores the backup
   - Maintains a retention policy for backups

6. `scripts/backup-redis.sh <namespace>`
   - Creates a backup of Redis data
   - Essential for queue mode to preserve workflow execution state
   - Maintains a retention policy for backups

7. `scripts/coordinated-backup.sh <namespace>`
   - Creates coordinated backups of both PostgreSQL and Redis
   - Ensures consistency between database and queue state
   - Creates a manifest file to track related backups

Make all scripts executable after cloning the repository:
```bash
chmod +x scripts/*.sh
```

## Quick Start

1. Clone this repository:
   ```bash
   git clone https://github.com/yourusername/n8n-azure-kubernetes.git
   cd n8n-azure-kubernetes
   ```

2. Make scripts executable:
   ```bash
   # Make all scripts executable
   chmod +x scripts/*.sh
   ```

3. Generate secrets:
   ```bash
   cd scripts
   ./generate-secrets.sh
   ```
   Save the generated credentials securely.

4. Update configuration:
   - Edit `kubernetes/base/n8n-deployment.yaml` to set your domain in N8N_HOST and WEBHOOK_URL
   - Edit `kubernetes/base/n8n-ingress.yaml` to set your domain in the host field

5. Install prerequisites:
   ```bash
   # Install nginx-ingress controller
   helm repo add ingress-nginx https://kubernetes.github.io/ingress-nginx
   helm repo update
   helm install nginx-ingress ingress-nginx/ingress-nginx

   # Install cert-manager
   helm repo add jetstack https://charts.jetstack.io
   helm repo update
   helm install cert-manager jetstack/cert-manager --namespace cert-manager --create-namespace --set installCRDs=true
   ```

6. Deploy n8n:
   ```bash
   # Create namespace
   kubectl apply -f kubernetes/base/namespace.yaml

   # Apply secrets
   kubectl apply -f kubernetes/secrets/generated/

   # Apply all other resources
   kubectl apply -f kubernetes/base/
   ```

7. Configure DNS:
   - Get the external IP of your ingress controller:
     ```bash
     kubectl get service nginx-ingress-controller
     ```
   - Create an A record pointing your domain to this IP address

## Environment-Specific Deployments

The repository uses Kustomize overlays to manage environment-specific configurations:

```bash
# Development
kubectl apply -k kubernetes/overlays/dev

# Staging
kubectl apply -k kubernetes/overlays/staging

# Production
kubectl apply -k kubernetes/overlays/prod
```

Each environment has specific configurations for:
- Resource requests and limits
- Scaling parameters
- High availability settings
- Pod Disruption Budgets

## Scaling

The deployment includes horizontal pod autoscaling based on CPU and memory utilization:

### Main Instance
```yaml
minReplicas: 1
maxReplicas: 2
metrics:
- CPU utilization: 70%
- Memory utilization: 80%
```

### Worker Instances
```yaml
minReplicas: 2
maxReplicas: 5
metrics:
- CPU utilization: 70%
- Memory utilization: 80%
```

## Storage

The deployment uses Azure managed disks with the following configurations:
- PostgreSQL data: 100GB Premium SSD
- n8n data: 50GB Premium SSD
- n8n files: 10GB Premium SSD
- Redis data: 10GB Premium SSD

## Backup and Recovery

### Automated Backups
The deployment includes automated backup jobs for:
- PostgreSQL database
- Redis data
- Coordinated backups of both systems

### Recovery Procedures
Detailed recovery procedures are available in the documentation for:
- Database recovery
- Redis recovery
- Coordinated recovery for queue mode
- Volume recovery from snapshots

## Monitoring

Monitor your deployment using:
```bash
# Check n8n pods
kubectl get pods -n n8n

# Check HPA status
kubectl get hpa -n n8n

# View n8n logs
kubectl logs -f -l app=n8n-main -n n8n
kubectl logs -f -l app=n8n-worker -n n8n

# Check PostgreSQL status
kubectl get pods -l app=postgres -n n8n

# Check Redis status
kubectl get pods -l app=redis -n n8n

# Check Pod Disruption Budgets
kubectl get pdb -n n8n

# Verify graceful shutdown settings
kubectl exec -n n8n <n8n-main-pod> -- env | grep N8N_GRACEFUL_SHUTDOWN_TIMEOUT
kubectl exec -n n8n <n8n-worker-pod> -- env | grep N8N_GRACEFUL_SHUTDOWN_TIMEOUT
```

## Security

- All sensitive data is stored in Kubernetes secrets
- TLS encryption is enabled by default
- PostgreSQL uses separate users for root and application access
- Redis is configured with authentication
- Network policies restrict pod communication
- Service account permissions are limited to required operations
- Pod security contexts enforce least privilege

## Troubleshooting

1. If pods are not starting, check the logs:
   ```bash
   kubectl describe pod <pod-name> -n n8n
   kubectl logs <pod-name> -n n8n
   ```

2. If database connection fails:
   ```bash
   kubectl exec -it <postgres-pod> -n n8n -- psql -U postgres
   ```

3. If Redis connection fails:
   ```bash
   kubectl exec -it <n8n-main-pod> -n n8n -- nc -zv redis 6379
   kubectl exec -it <n8n-worker-pod> -n n8n -- nc -zv redis 6379
   ```

4. If queue mode is not working:
   ```bash
   # Check Redis queues
   kubectl exec -it <redis-pod> -n n8n -- redis-cli KEYS "bull:n8n-*"
   
   # Check worker logs
   kubectl logs -l app=n8n-worker -n n8n
   ```

5. If ingress is not working:
   ```bash
   kubectl describe ingress n8n-ingress -n n8n
   ```

6. For more detailed troubleshooting, refer to the troubleshooting guide in the docs directory.

## Documentation

Detailed documentation is available in the `docs` directory:

- `docs/azure-prerequisites.md`: Azure resources and configurations required
- `docs/backup-and-recovery.md`: Backup and disaster recovery procedures
- `docs/environment-overlays.md`: Environment-specific configurations
- `docs/scaling.md`: Scaling configuration and best practices
- `docs/security.md`: Security best practices
- `docs/queue-mode-summary.md`: Queue mode configuration summary
- `docs/troubleshooting.md`: Troubleshooting guide

## Contributing

Contributions are welcome! Please feel free to submit a Pull Request.

## License

This project is licensed under the MIT License - see the LICENSE file for details. 