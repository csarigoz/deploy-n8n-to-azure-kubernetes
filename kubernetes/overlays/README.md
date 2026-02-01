# Environment Overlays for n8n on AKS

This directory contains Kustomize overlays for deploying n8n to different environments (development, staging, and production). Each overlay builds upon the base configuration while providing environment-specific customizations.

## Overview

Kustomize overlays allow you to:
- Maintain a common base configuration
- Specify only the differences for each environment
- Deploy consistently across environments
- Follow the DRY (Don't Repeat Yourself) principle

## Directory Structure

```
overlays/
├── README.md           # This file
├── dev/                # Development environment overlay
│   ├── kustomization.yaml
│   └── patches/        # Environment-specific patches
├── staging/            # Staging environment overlay
│   ├── kustomization.yaml
│   └── patches/        # Environment-specific patches
└── prod/               # Production environment overlay
    ├── kustomization.yaml
    └── patches/        # Environment-specific patches
```

Each environment directory contains:
- `kustomization.yaml`: Defines how to build upon the base configuration
- `patches/`: Directory containing YAML patches for specific resources

## Environment Configurations

### Development Environment (`dev/`)

The development environment is optimized for:
- Minimal resource usage
- Faster startup times
- Lower costs
- Simplified configuration for development purposes

Key configurations:
- Reduced resource requests and limits
- Fewer replicas for worker instances
- Simplified high availability settings
- Basic monitoring

### Staging Environment (`staging/`)

The staging environment is designed to:
- Mirror production configuration at a smaller scale
- Provide a testing ground for production deployments
- Validate configurations before production rollout
- Balance between cost and production-like behavior

Key configurations:
- Moderate resource allocations
- Scaled-down version of production configuration
- Standard high availability settings
- Full monitoring setup

### Production Environment (`prod/`)

The production environment is optimized for:
- Maximum reliability and availability
- Performance under load
- Proper scaling for production workloads
- Comprehensive monitoring and alerting

Key configurations:
- Higher resource allocations
- More worker replicas
- Stricter high availability settings
- Comprehensive monitoring and alerting
- More aggressive scaling parameters

## Key Differences Between Environments

### Resource Allocations

| Component    | Development          | Staging              | Production           |
|--------------|----------------------|----------------------|----------------------|
| n8n Main     | 500m CPU, 1Gi Memory | 1 CPU, 2Gi Memory    | 2 CPU, 4Gi Memory    |
| n8n Worker   | 500m CPU, 1Gi Memory | 1 CPU, 2Gi Memory    | 2 CPU, 4Gi Memory    |
| PostgreSQL   | 500m CPU, 1Gi Memory | 1 CPU, 2Gi Memory    | 2 CPU, 4Gi Memory    |
| Redis        | 250m CPU, 512Mi Memory | 500m CPU, 1Gi Memory | 1 CPU, 2Gi Memory    |

### Scaling Parameters

| Component    | Development          | Staging              | Production           |
|--------------|----------------------|----------------------|----------------------|
| n8n Main     | 1-2 replicas, 80% CPU/Mem | 1-2 replicas, 75% CPU/Mem | 1-2 replicas, 70% CPU/Mem |
| n8n Worker   | 1-3 replicas, 80% CPU/Mem | 2-4 replicas, 75% CPU/Mem | 2-5 replicas, 70% CPU/Mem |

### High Availability Settings

| Setting                      | Development | Staging | Production |
|------------------------------|-------------|---------|------------|
| Main PDB minAvailable        | 1           | 1       | 1          |
| Worker PDB minAvailable      | 1           | 1       | 2          |
| Graceful Shutdown Timeout    | 60s         | 60s     | 60s        |
| Termination Grace Period     | 60s         | 90s     | 120s       |

## Using the Overlays

### Deployment

To deploy to a specific environment:

```bash
# Development
kubectl apply -k kubernetes/overlays/dev

# Staging
kubectl apply -k kubernetes/overlays/staging

# Production
kubectl apply -k kubernetes/overlays/prod
```

### Preview Changes

To preview the generated manifests without applying them:

```bash
# Development
kubectl kustomize kubernetes/overlays/dev

# Staging
kubectl kustomize kubernetes/overlays/staging

# Production
kubectl kustomize kubernetes/overlays/prod
```

### Customizing Environments

To customize an environment:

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

1. **Environment Isolation**
   - Use separate namespaces for each environment
   - Maintain strict access controls between environments
   - Use environment-specific secrets

2. **Resource Management**
   - Start with conservative resource allocations
   - Monitor actual usage patterns
   - Adjust based on real-world requirements
   - Keep development resources minimal
   - Ensure production has adequate capacity

3. **Configuration Management**
   - Keep sensitive data in secrets
   - Use ConfigMaps for non-sensitive configuration
   - Document all environment-specific variables
   - Version control all changes

4. **Testing**
   - Test changes in development first
   - Promote to staging after validation
   - Use staging for final verification
   - Maintain parity with production

5. **Queue Mode Considerations**
   - Ensure Redis is properly sized for your workload
   - Monitor Redis memory usage and performance
   - Scale worker instances based on workflow execution load
   - Keep main instance count low (typically 1-2 for HA)

6. **High Availability Practices**
   - Configure appropriate Pod Disruption Budgets for each environment
   - Set proper graceful shutdown timeouts based on workflow complexity
   - Ensure termination grace periods are longer than graceful shutdown timeouts
   - Test pod termination scenarios to verify graceful handling

## Troubleshooting

If you encounter issues with environment-specific configurations:

1. Verify the kustomization.yaml file:
   ```bash
   cat kubernetes/overlays/<environment>/kustomization.yaml
   ```

2. Preview the generated manifests:
   ```bash
   kubectl kustomize kubernetes/overlays/<environment>
   ```

3. Check for syntax errors:
   ```bash
   kubectl apply -k kubernetes/overlays/<environment> --dry-run=client
   ```

4. Verify that patches are correctly targeting resources:
   ```bash
   # Example for checking a specific patch
   cat kubernetes/overlays/<environment>/patches/n8n-main-deployment.yaml
   ```

5. Ensure all required patches are present:
   ```bash
   ls -la kubernetes/overlays/<environment>/patches/
   ```

## Further Reading

For more detailed information about environment-specific configurations, refer to:
- `docs/environment-overlays.md`: Comprehensive guide to environment overlays
- `docs/scaling.md`: Scaling configuration and best practices
- `docs/security.md`: Security best practices for different environments 