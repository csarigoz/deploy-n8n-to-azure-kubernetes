# Environment Overlays for n8n on AKS

This document provides detailed information about using Kustomize overlays to manage different environments for your n8n deployment.

## Overview

The repository uses Kustomize overlays to manage environment-specific configurations while maintaining a common base configuration. This approach allows you to:

- Keep configurations DRY (Don't Repeat Yourself)
- Manage environment-specific differences clearly
- Deploy consistently across environments
- Scale resources appropriately per environment

## Queue Mode Configuration

All environments use n8n's queue mode for improved scalability and performance. This setup includes:

- A main n8n instance that handles API requests, UI, and triggers
- Worker instances that process workflow executions
- Redis as the message broker between main and worker instances

The base configuration includes:

```yaml
# Main instance
- name: EXECUTIONS_MODE
  value: "queue"
- name: QUEUE_BULL_REDIS_HOST
  value: redis.n8n.svc.cluster.local
- name: QUEUE_BULL_REDIS_PORT
  value: "6379"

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

To ensure high availability and proper handling of pod terminations, the following configurations are applied:

### Graceful Shutdown

```yaml
# Main and Worker instances
- name: N8N_GRACEFUL_SHUTDOWN_TIMEOUT
  value: "60"  # 60 seconds to complete in-progress workflows

# Pod specification
terminationGracePeriodSeconds: 90  # Should be longer than the graceful shutdown timeout
```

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

## Environment Configurations

### Development Environment

Located in `kubernetes/overlays/dev/`

Resource Configuration:
```yaml
# n8n main
resources:
  requests:
    cpu: "500m"
    memory: 1Gi
  limits:
    cpu: "1"
    memory: 2Gi

# n8n worker
resources:
  requests:
    cpu: "500m"
    memory: 1Gi
  limits:
    cpu: "1"
    memory: 2Gi

# PostgreSQL
resources:
  requests:
    cpu: "500m"
    memory: 1Gi
  limits:
    cpu: "1"
    memory: 2Gi

# Redis
resources:
  requests:
    cpu: "250m"
    memory: 512Mi
  limits:
    cpu: "500m"
    memory: 1Gi
```

Scaling Configuration:
```yaml
# Main instance
minReplicas: 1
maxReplicas: 2
metrics:
  - CPU utilization: 80%
  - Memory utilization: 80%

# Worker instances
minReplicas: 1
maxReplicas: 3
metrics:
  - CPU utilization: 80%
  - Memory utilization: 80%
```

High Availability Configuration:
```yaml
# Development environment may use less strict HA settings
terminationGracePeriodSeconds: 60

# PDB for development
spec:
  minAvailable: 1  # Ensure at least one pod is available during disruptions
```

### Staging Environment

Located in `kubernetes/overlays/staging/`

Resource Configuration:
```yaml
# n8n main
resources:
  requests:
    cpu: "1"
    memory: 2Gi
  limits:
    cpu: "2"
    memory: 4Gi

# n8n worker
resources:
  requests:
    cpu: "1"
    memory: 2Gi
  limits:
    cpu: "2"
    memory: 4Gi

# PostgreSQL
resources:
  requests:
    cpu: "1"
    memory: 2Gi
  limits:
    cpu: "2"
    memory: 4Gi

# Redis
resources:
  requests:
    cpu: "500m"
    memory: 1Gi
  limits:
    cpu: "1"
    memory: 2Gi
```

Scaling Configuration:
```yaml
# Main instance
minReplicas: 1
maxReplicas: 2
metrics:
  - CPU utilization: 75%
  - Memory utilization: 75%

# Worker instances
minReplicas: 2
maxReplicas: 4
metrics:
  - CPU utilization: 75%
  - Memory utilization: 75%
```

High Availability Configuration:
```yaml
# Staging uses standard HA settings
terminationGracePeriodSeconds: 90

# PDB for staging
spec:
  minAvailable: 1  # For main instance
  minAvailable: 1  # For worker instances, allowing some disruption while maintaining service
```

### Production Environment

Located in `kubernetes/overlays/prod/`

Resource Configuration:
```yaml
# n8n main
resources:
  requests:
    cpu: "2"
    memory: 4Gi
  limits:
    cpu: "4"
    memory: 8Gi

# n8n worker
resources:
  requests:
    cpu: "2"
    memory: 4Gi
  limits:
    cpu: "4"
    memory: 8Gi

# PostgreSQL
resources:
  requests:
    cpu: "2"
    memory: 4Gi
  limits:
    cpu: "4"
    memory: 8Gi

# Redis
resources:
  requests:
    cpu: "1"
    memory: 2Gi
  limits:
    cpu: "2"
    memory: 4Gi
```

Scaling Configuration:
```yaml
# Main instance
minReplicas: 1
maxReplicas: 2
metrics:
  - CPU utilization: 70%
  - Memory utilization: 80%

# Worker instances
minReplicas: 2
maxReplicas: 5
metrics:
  - CPU utilization: 70%
  - Memory utilization: 80%
```

High Availability Configuration:
```yaml
# Production uses strict HA settings
terminationGracePeriodSeconds: 120  # Extra time for production workloads

# PDB for production
spec:
  minAvailable: 1  # For main instance, must always have one available
  minAvailable: 2  # For worker instances, ensure at least 2 workers are always available
```

## Using the Overlays

### Deployment

Deploy to a specific environment:

```bash
# Development
kubectl apply -k kubernetes/overlays/dev

# Staging
kubectl apply -k kubernetes/overlays/staging

# Production
kubectl apply -k kubernetes/overlays/prod
```

### Preview Changes

Preview the generated manifests:

```bash
# Development
kubectl kustomize kubernetes/overlays/dev

# Staging
kubectl kustomize kubernetes/overlays/staging

# Production
kubectl kustomize kubernetes/overlays/prod
```

### Customizing Environments

1. Edit the appropriate files in `kubernetes/overlays/<environment>/patches/`:
   - `n8n-main-deployment.yaml` - n8n main instance configuration
   - `n8n-worker-deployment.yaml` - n8n worker configuration
   - `postgres-deployment.yaml` - PostgreSQL configuration
   - `redis-deployment.yaml` - Redis configuration
   - `n8n-main-hpa.yaml` - Main instance scaling configuration
   - `n8n-worker-hpa.yaml` - Worker scaling configuration
   - `n8n-ingress.yaml` - Ingress configuration
   - `n8n-main-pdb.yaml` - Main instance Pod Disruption Budget
   - `n8n-worker-pdb.yaml` - Worker instance Pod Disruption Budget

2. Apply the changes:
   ```bash
   kubectl apply -k kubernetes/overlays/<environment>
   ```

## Best Practices

1. Environment Isolation
   - Use separate namespaces for each environment
   - Maintain strict access controls between environments
   - Use environment-specific secrets

2. Resource Management
   - Start with conservative resource allocations
   - Monitor actual usage patterns
   - Adjust based on real-world requirements
   - Keep development resources minimal
   - Ensure production has adequate capacity

3. Configuration Management
   - Keep sensitive data in secrets
   - Use ConfigMaps for non-sensitive configuration
   - Document all environment-specific variables
   - Version control all changes

4. Testing
   - Test changes in development first
   - Promote to staging after validation
   - Use staging for final verification
   - Maintain parity with production

5. Queue Mode Considerations
   - Ensure Redis is properly sized for your workload
   - Monitor Redis memory usage and performance
   - Scale worker instances based on workflow execution load
   - Keep main instance count low (typically 1-2 for HA)

6. High Availability Practices
   - Configure appropriate Pod Disruption Budgets for each environment
   - Set proper graceful shutdown timeouts based on workflow complexity
   - Ensure termination grace periods are longer than graceful shutdown timeouts
   - Test pod termination scenarios to verify graceful handling

## Monitoring and Maintenance

### Resource Monitoring

Monitor resource usage per environment:

```bash
# Get resource usage for pods
kubectl top pods -n n8n-<env>

# Get HPA status
kubectl get hpa -n n8n-<env>

# Watch scaling events
kubectl get events -n n8n-<env> --watch

# Monitor Redis performance
kubectl exec -it <redis-pod> -n n8n-<env> -- redis-cli info | grep used_memory
```

### Configuration Verification

Verify environment configurations:

```bash
# List all resources in the environment
kubectl get all -n n8n-<env>

# Check environment-specific configurations
kubectl describe configmaps -n n8n-<env>
kubectl describe secrets -n n8n-<env>

# Verify queue mode configuration
kubectl exec -n n8n-<env> <n8n-main-pod> -- env | grep -E 'QUEUE|EXECUTIONS|REDIS'
kubectl exec -n n8n-<env> <n8n-worker-pod> -- env | grep -E 'QUEUE|EXECUTIONS|REDIS'

# Check Pod Disruption Budgets
kubectl get pdb -n n8n-<env>
kubectl describe pdb -n n8n-<env>

# Verify graceful shutdown settings
kubectl exec -n n8n-<env> <n8n-main-pod> -- env | grep N8N_GRACEFUL_SHUTDOWN_TIMEOUT
kubectl exec -n n8n-<env> <n8n-worker-pod> -- env | grep N8N_GRACEFUL_SHUTDOWN_TIMEOUT
```

## Troubleshooting

1. Configuration Issues
   ```bash
   # View kustomize output
   kubectl kustomize kubernetes/overlays/<env>

   # Check for syntax errors
   kubectl apply -k kubernetes/overlays/<env> --dry-run=client
   ```

2. Resource Issues
   ```bash
   # Check pod status
   kubectl describe pods -n n8n-<env>

   # View pod logs
   kubectl logs -f -l app=n8n-main -n n8n-<env>
   kubectl logs -f -l app=n8n-worker -n n8n-<env>
   ```

3. Scaling Issues
   ```bash
   # Check HPA status
   kubectl describe hpa -n n8n-<env>

   # View scaling events
   kubectl get events -n n8n-<env> | grep -i "scaling"
   ```

4. Queue Mode Issues
   ```bash
   # Check Redis connectivity
   kubectl exec -n n8n-<env> <n8n-main-pod> -- nc -zv redis 6379
   kubectl exec -n n8n-<env> <n8n-worker-pod> -- nc -zv redis 6379
   
   # Check Redis logs
   kubectl logs -f -l app=redis -n n8n-<env>
   
   # Check worker logs
   kubectl logs -f -l app=n8n-worker -n n8n-<env>
   ```

5. Pod Disruption Budget Issues
   ```bash
   # Check PDB status
   kubectl get pdb -n n8n-<env>
   kubectl describe pdb -n n8n-<env>
   
   # Check if PDBs are being respected during node maintenance
   kubectl drain <node-name> --ignore-daemonsets
   kubectl get pods -n n8n-<env> -o wide
   ```

## Migration Between Environments

1. Promoting Changes
   ```bash
   # Test in development
   kubectl apply -k kubernetes/overlays/dev

   # Promote to staging
   kubectl apply -k kubernetes/overlays/staging

   # Deploy to production
   kubectl apply -k kubernetes/overlays/prod
   ```

2. Data Migration
   - Use backup and restore procedures
   - Maintain data consistency
   - Validate after migration
   - Document migration steps 