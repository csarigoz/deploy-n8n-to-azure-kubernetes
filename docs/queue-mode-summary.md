# n8n Queue Mode Setup Summary

This document provides a summary of the n8n queue mode configuration in our Azure Kubernetes Service deployment.

## Architecture Overview

Our n8n deployment uses queue mode for improved scalability and performance. The architecture consists of:

1. **Main Instance**: Handles API requests, UI serving, and workflow triggers
2. **Worker Instances**: Process workflow executions
3. **Redis**: Acts as the message broker between main and worker instances
4. **PostgreSQL**: Stores workflow data and execution results

## Current Configuration

### Main Instance

```yaml
# Command
command: ["/bin/sh"]
args:
- -c
- |
  mkdir -p /home/node/.n8n/binaryData/workflows && \
  sleep 5 && \
  n8n start

# Environment Variables
- name: EXECUTIONS_MODE
  value: "queue"
- name: QUEUE_BULL_REDIS_HOST
  value: redis.n8n.svc.cluster.local
- name: QUEUE_BULL_REDIS_PORT
  value: "6379"
- name: N8N_GRACEFUL_SHUTDOWN_TIMEOUT
  value: "60"
```

### Worker Instances

```yaml
# Command
command: ["/bin/sh"]
args:
- -c
- |
  mkdir -p /home/node/.n8n/binaryData/workflows && \
  sleep 5 && \
  n8n worker

# Environment Variables
- name: EXECUTIONS_MODE
  value: "queue"
- name: QUEUE_BULL_REDIS_HOST
  value: redis.n8n.svc.cluster.local
- name: QUEUE_BULL_REDIS_PORT
  value: "6379"
- name: QUEUE_HEALTH_CHECK_ACTIVE
  value: "true"
- name: N8N_GRACEFUL_SHUTDOWN_TIMEOUT
  value: "60"
```

### Redis Configuration

```yaml
# Deployment
apiVersion: apps/v1
kind: Deployment
metadata:
  name: redis
  namespace: n8n
spec:
  replicas: 1
  selector:
    matchLabels:
      app: redis
  template:
    metadata:
      labels:
        app: redis
    spec:
      containers:
      - name: redis
        image: redis:7.4.2
        ports:
        - containerPort: 6379
        resources:
          requests:
            cpu: "500m"
            memory: 1Gi
          limits:
            cpu: "1"
            memory: 2Gi
        volumeMounts:
        - name: redis-data
          mountPath: /data
      volumes:
      - name: redis-data
        persistentVolumeClaim:
          claimName: redis-data

# Service
apiVersion: v1
kind: Service
metadata:
  name: redis
  namespace: n8n
spec:
  selector:
    app: redis
  ports:
  - port: 6379
    targetPort: 6379
  type: ClusterIP
```

## High Availability Configuration

To ensure high availability and proper handling of pod terminations, the following configurations are applied:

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

### Graceful Termination

```yaml
# Pod specification for both main and worker deployments
terminationGracePeriodSeconds: 90  # Should be longer than the graceful shutdown timeout
```

## Scaling Configuration

### Main Instance

```yaml
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata:
  name: n8n-main-hpa
  namespace: n8n
spec:
  scaleTargetRef:
    apiVersion: apps/v1
    kind: Deployment
    name: n8n-main
  minReplicas: 1
  maxReplicas: 2
  metrics:
  - type: Resource
    resource:
      name: cpu
      target:
        type: Utilization
        averageUtilization: 70
  - type: Resource
    resource:
      name: memory
      target:
        type: Utilization
        averageUtilization: 80
```

### Worker Instances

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
  maxReplicas: 5
  metrics:
  - type: Resource
    resource:
      name: cpu
      target:
        type: Utilization
        averageUtilization: 70
  - type: Resource
    resource:
      name: memory
      target:
        type: Utilization
        averageUtilization: 80
```

## Verification Commands

### Check Queue Mode Configuration

```bash
# Check main instance configuration
kubectl exec -it <n8n-main-pod> -n n8n -- env | grep -E 'EXECUTIONS_MODE|QUEUE_BULL_REDIS_HOST|QUEUE_BULL_REDIS_PORT|N8N_GRACEFUL_SHUTDOWN_TIMEOUT'

# Check worker configuration
kubectl exec -it <n8n-worker-pod> -n n8n -- env | grep -E 'EXECUTIONS_MODE|QUEUE_BULL_REDIS_HOST|QUEUE_BULL_REDIS_PORT|N8N_GRACEFUL_SHUTDOWN_TIMEOUT'
```

### Verify Redis Connection

```bash
# Test Redis connectivity from main instance
kubectl exec -it <n8n-main-pod> -n n8n -- nc -zv redis 6379

# Test Redis connectivity from worker instance
kubectl exec -it <n8n-worker-pod> -n n8n -- nc -zv redis 6379
```

### Check Queue Status

```bash
# List all queues
kubectl exec -it <redis-pod> -n n8n -- redis-cli KEYS "bull:n8n-*"

# Check waiting jobs
kubectl exec -it <redis-pod> -n n8n -- redis-cli LLEN bull:n8n-queue:wait

# Check active jobs
kubectl exec -it <redis-pod> -n n8n -- redis-cli LLEN bull:n8n-queue:active
```

### Verify High Availability Configuration

```bash
# Check Pod Disruption Budgets
kubectl get pdb -n n8n
kubectl describe pdb -n n8n

# Check termination grace period
kubectl get pods <n8n-main-pod> -n n8n -o jsonpath='{.spec.terminationGracePeriodSeconds}'
kubectl get pods <n8n-worker-pod> -n n8n -o jsonpath='{.spec.terminationGracePeriodSeconds}'
```

## Best Practices

1. **Scaling**
   - Scale workers more aggressively than main instances
   - Keep main instance count low (typically 1-2 for HA)
   - Monitor Redis performance and scale as needed

2. **Security**
   - Ensure the same encryption key is used across all n8n instances
   - Configure Redis authentication
   - Implement network policies to restrict Redis access

3. **Backup and Recovery**
   - Back up both PostgreSQL and Redis regularly
   - Test recovery procedures periodically
   - Verify queue functionality after recovery

4. **Monitoring**
   - Monitor Redis memory usage and performance
   - Track queue length and execution times
   - Set up alerts for Redis connectivity issues
   - Monitor graceful shutdown events and durations

5. **High Availability**
   - Configure Pod Disruption Budgets for all components
   - Set appropriate graceful shutdown timeouts
   - Ensure termination grace periods are longer than shutdown timeouts
   - Test pod termination scenarios to verify workflow handling

## Troubleshooting

1. **Worker Not Processing Jobs**
   - Verify Redis connectivity
   - Check worker logs for errors
   - Ensure encryption keys match between main and worker instances

2. **Redis Issues**
   - Monitor Redis memory usage
   - Check for Redis connection timeouts
   - Verify Redis service is accessible

3. **Performance Issues**
   - Adjust worker concurrency settings
   - Scale worker instances based on workload
   - Monitor Redis performance metrics

4. **Pod Termination Issues**
   - Check logs for graceful shutdown messages
   - Verify workflows complete during termination
   - Adjust graceful shutdown timeout if needed
   - Ensure PDBs are correctly configured 