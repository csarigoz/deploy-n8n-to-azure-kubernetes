# Scaling n8n on Azure Kubernetes Service

This document provides detailed information about scaling your n8n deployment on AKS.

## Queue Mode Architecture

The n8n deployment uses queue mode for improved scalability and performance. This architecture consists of:

1. **Main Instance**: Handles API requests, UI serving, and workflow triggers
2. **Worker Instances**: Process workflow executions
3. **Redis**: Acts as the message broker between main and worker instances
4. **PostgreSQL**: Stores workflow data and execution results

This separation allows for independent scaling of the UI/API layer and the execution layer.

## Horizontal Pod Autoscaling

### Main Instance

The n8n main deployment uses Horizontal Pod Autoscaling (HPA) to automatically scale based on resource utilization:

```yaml
minReplicas: 1
maxReplicas: 2
metrics:
- CPU utilization: 70%
- Memory utilization: 80%
```

Note: For the main instance, scaling beyond 1-2 replicas is typically only needed for high availability, as the main instance primarily handles API requests and triggers.

### Worker Instances

The n8n worker deployment uses Horizontal Pod Autoscaling (HPA) to automatically scale based on resource utilization:

```yaml
minReplicas: 2
maxReplicas: 5
metrics:
- CPU utilization: 70%
- Memory utilization: 80%
```

Worker instances can be scaled more aggressively as they handle the actual workflow executions.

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

1. Edit `kubernetes/base/n8n-main-hpa.yaml` or `kubernetes/base/n8n-worker-hpa.yaml`
2. Apply changes:
   ```bash
   kubectl apply -f kubernetes/base/n8n-main-hpa.yaml
   kubectl apply -f kubernetes/base/n8n-worker-hpa.yaml
   ```

## Graceful Scaling with Pod Disruption Budgets

To ensure that scaling operations don't disrupt workflow executions, the deployment includes Pod Disruption Budgets (PDBs):

### Main Instance PDB

```yaml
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
```

This ensures that at least one main instance is always available during voluntary disruptions like node drains or upgrades.

### Worker Instance PDB

```yaml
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

This ensures that at least one worker instance is always available to process workflow executions during disruptions.

### Graceful Shutdown Configuration

To allow workflows to complete before pods are terminated during scaling operations:

```yaml
# Environment variable in both main and worker deployments
- name: N8N_GRACEFUL_SHUTDOWN_TIMEOUT
  value: "60"  # 60 seconds to complete in-progress workflows

# Pod specification
terminationGracePeriodSeconds: 90  # Should be longer than the graceful shutdown timeout
```

This configuration gives n8n 60 seconds to complete in-progress workflows before the pod is terminated, and Kubernetes waits 90 seconds total before forcefully terminating the pod.

## Resource Requests and Limits

The n8n deployment has the following resource configurations:

### n8n Main Pods
```yaml
resources:
  requests:
    cpu: "1"
    memory: 2Gi
  limits:
    cpu: "2"
    memory: 4Gi
```

### n8n Worker Pods
```yaml
resources:
  requests:
    cpu: "1"
    memory: 2Gi
  limits:
    cpu: "2"
    memory: 4Gi
```

### Redis Pod
```yaml
resources:
  requests:
    cpu: "500m"
    memory: 1Gi
  limits:
    cpu: "1"
    memory: 2Gi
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
   kubectl apply -f kubernetes/base/n8n-main-deployment.yaml
   kubectl apply -f kubernetes/base/n8n-worker-deployment.yaml
   kubectl apply -f kubernetes/base/redis-deployment.yaml
   kubectl apply -f kubernetes/base/postgres-deployment.yaml
   ```

## Storage Scaling

The deployment uses Azure Premium SSDs with the following configurations:

- PostgreSQL: 100GB
- n8n Data: 50GB
- n8n Files: 10GB
- Redis: 10GB

To increase storage:

1. Stop the affected deployment
2. Edit the PVC in `kubernetes/base/postgres-pvc.yaml`, `kubernetes/base/n8n-pvcs.yaml`, or `kubernetes/base/redis-pvc.yaml`
3. Apply changes:
   ```bash
   kubectl apply -f kubernetes/base/postgres-pvc.yaml
   kubectl apply -f kubernetes/base/n8n-pvcs.yaml
   kubectl apply -f kubernetes/base/redis-pvc.yaml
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

## Queue Mode Scaling Considerations

### Redis Scaling

Redis is a critical component in queue mode. Monitor Redis performance and scale as needed:

1. Monitor Redis memory usage:
   ```bash
   kubectl exec -it <redis-pod> -n n8n -- redis-cli info | grep used_memory
   ```

2. Monitor Redis CPU usage:
   ```bash
   kubectl top pod <redis-pod> -n n8n
   ```

3. If Redis becomes a bottleneck, consider:
   - Increasing Redis resources
   - Using a Redis cluster for high availability
   - Implementing Redis persistence for data safety

### Worker Scaling Strategies

1. **CPU/Memory Based**: Default HPA configuration
2. **Queue Length Based**: Consider implementing custom metrics for scaling based on queue length
3. **Time-based Scaling**: For predictable workloads, consider scheduled scaling

Example custom metric for queue length:
```yaml
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata:
  name: n8n-worker-hpa
  namespace: n8n
spec:
  scaleTargetRef:
    apiVersion: apps/v1
    kind: Deployment
    name: n8n-worker
  minReplicas: 2
  maxReplicas: 10
  metrics:
  - type: External
    external:
      metric:
        name: redis_queue_length
      target:
        type: AverageValue
        averageValue: 10
```

## Handling Node Maintenance and Disruptions

When performing node maintenance or during cluster upgrades, it's important to ensure workflow executions are not disrupted:

1. **Check PDB Status Before Maintenance**:
   ```bash
   kubectl get pdb -n n8n
   ```

2. **Drain Nodes Properly**:
   ```bash
   # This respects PDBs and allows for graceful termination
   kubectl drain <node-name> --ignore-daemonsets --delete-emptydir-data
   ```

3. **Monitor Pod Migrations**:
   ```bash
   kubectl get pods -n n8n -o wide --watch
   ```

4. **Verify Queue Processing Continues**:
   ```bash
   # Check Redis queue lengths during maintenance
   kubectl exec -it <redis-pod> -n n8n -- redis-cli LLEN bull:n8n-queue:wait
   kubectl exec -it <redis-pod> -n n8n -- redis-cli LLEN bull:n8n-queue:active
   ```

## Monitoring Scaling

Monitor your scaling metrics:

```bash
# Watch HPAs
kubectl get hpa -n n8n -w

# Check pod resources
kubectl top pods -n n8n

# Check node resources
kubectl top nodes

# Monitor Redis queue
kubectl exec -it <redis-pod> -n n8n -- redis-cli -h localhost LLEN bull:n8n-queue:wait

# Check PDB status
kubectl get pdb -n n8n

# Monitor graceful shutdowns
kubectl logs -l app=n8n-worker -n n8n | grep "graceful shutdown"
```

## Best Practices

1. Start with conservative scaling thresholds
2. Monitor actual resource usage patterns
3. Adjust based on observed behavior
4. Consider time-based scaling for predictable loads
5. Keep buffer capacity for spikes
6. Regular review of scaling metrics
7. For queue mode:
   - Scale workers more aggressively than main instances
   - Ensure Redis is properly sized for your workload
   - Monitor queue length and execution times
   - Consider worker concurrency settings based on workflow complexity
8. For high availability:
   - Configure appropriate Pod Disruption Budgets
   - Set proper graceful shutdown timeouts
   - Ensure termination grace periods are longer than graceful shutdown timeouts
   - Test pod termination scenarios to verify graceful handling 