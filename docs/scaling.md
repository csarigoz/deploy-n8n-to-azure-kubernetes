# Scaling n8n on Azure Kubernetes Service

This document provides detailed information about scaling your n8n deployment on AKS.

## Horizontal Pod Autoscaling

The n8n deployment uses Horizontal Pod Autoscaling (HPA) to automatically scale based on resource utilization:

```yaml
minReplicas: 2
maxReplicas: 5
metrics:
- CPU utilization: 70%
- Memory utilization: 80%
```

### Scaling Behavior

- Scale Up:
  - Triggers when either CPU > 70% or Memory > 80%
  - Adds one pod every 60 seconds
  - 60-second stabilization window

- Scale Down:
  - Triggers when both CPU < 70% and Memory < 80%
  - Removes one pod every 300 seconds
  - 300-second stabilization window

### Modifying Scaling Parameters

To modify the scaling parameters:

1. Edit `kubernetes/base/n8n-hpa.yaml`
2. Apply changes:
   ```bash
   kubectl apply -f kubernetes/base/n8n-hpa.yaml
   ```

## Resource Requests and Limits

The n8n deployment has the following resource configurations:

### n8n Pods
```yaml
resources:
  requests:
    cpu: "1"
    memory: 2Gi
  limits:
    cpu: "2"
    memory: 4Gi
```

### PostgreSQL Pod
```yaml
resources:
  requests:
    cpu: "1"
    memory: 2Gi
  limits:
    cpu: "2"
    memory: 4Gi
```

### Adjusting Resources

To modify resource allocations:

1. Edit the respective deployment files
2. Apply changes:
   ```bash
   kubectl apply -f kubernetes/base/n8n-deployment.yaml
   kubectl apply -f kubernetes/base/postgres-deployment.yaml
   ```

## Storage Scaling

The deployment uses Azure Premium SSDs with the following configurations:

- PostgreSQL: 100GB
- n8n Data: 50GB
- n8n Files: 10GB

To increase storage:

1. Stop the affected deployment
2. Edit the PVC in `kubernetes/base/postgres-pvc.yaml` or `kubernetes/base/n8n-pvcs.yaml`
3. Apply changes:
   ```bash
   kubectl apply -f kubernetes/base/postgres-pvc.yaml
   kubectl apply -f kubernetes/base/n8n-pvcs.yaml
   ```

Note: PVC size cannot be decreased once set.

## Node Pool Scaling

For the AKS cluster itself, consider:

1. Vertical Scaling (Node Size):
   ```bash
   az aks nodepool update \
     --resource-group myResourceGroup \
     --cluster-name myAKSCluster \
     --name myNodePool \
     --node-vm-size Standard_D4s_v3
   ```

2. Horizontal Scaling (Node Count):
   ```bash
   az aks nodepool scale \
     --resource-group myResourceGroup \
     --cluster-name myAKSCluster \
     --name myNodePool \
     --node-count 3
   ```

## Monitoring Scaling

Monitor your scaling metrics:

```bash
# Watch HPA
kubectl get hpa -n n8n -w

# Check pod resources
kubectl top pods -n n8n

# Check node resources
kubectl top nodes
```

## Best Practices

1. Start with conservative scaling thresholds
2. Monitor actual resource usage patterns
3. Adjust based on observed behavior
4. Consider time-based scaling for predictable loads
5. Keep buffer capacity for spikes
6. Regular review of scaling metrics 