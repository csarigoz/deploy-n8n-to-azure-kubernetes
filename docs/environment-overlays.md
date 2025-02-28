# Environment Overlays for n8n on AKS

This document provides detailed information about using Kustomize overlays to manage different environments for your n8n deployment.

## Overview

The repository uses Kustomize overlays to manage environment-specific configurations while maintaining a common base configuration. This approach allows you to:

- Keep configurations DRY (Don't Repeat Yourself)
- Manage environment-specific differences clearly
- Deploy consistently across environments
- Scale resources appropriately per environment

## Environment Configurations

### Development Environment

Located in `kubernetes/overlays/dev/`

Resource Configuration:
```yaml
# n8n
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
```

Scaling Configuration:
```yaml
minReplicas: 1
maxReplicas: 3
metrics:
  - CPU utilization: 80%
  - Memory utilization: 80%
```

### Staging Environment

Located in `kubernetes/overlays/staging/`

Resource Configuration:
```yaml
# n8n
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
```

Scaling Configuration:
```yaml
minReplicas: 2
maxReplicas: 4
metrics:
  - CPU utilization: 75%
  - Memory utilization: 75%
```

### Production Environment

Located in `kubernetes/overlays/prod/`

Resource Configuration:
```yaml
# n8n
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
```

Scaling Configuration:
```yaml
minReplicas: 2
maxReplicas: 5
metrics:
  - CPU utilization: 70%
  - Memory utilization: 80%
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
   - `n8n-deployment.yaml` - n8n configuration
   - `postgres-deployment.yaml` - PostgreSQL configuration
   - `n8n-hpa.yaml` - Scaling configuration
   - `n8n-ingress.yaml` - Ingress configuration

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
```

### Configuration Verification

Verify environment configurations:

```bash
# List all resources in the environment
kubectl get all -n n8n-<env>

# Check environment-specific configurations
kubectl describe configmaps -n n8n-<env>
kubectl describe secrets -n n8n-<env>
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
   kubectl logs -f -l service=n8n -n n8n-<env>
   ```

3. Scaling Issues
   ```bash
   # Check HPA status
   kubectl describe hpa -n n8n-<env>

   # View scaling events
   kubectl get events -n n8n-<env> | grep -i "scaling"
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