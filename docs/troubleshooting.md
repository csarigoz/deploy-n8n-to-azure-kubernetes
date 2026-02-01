# Troubleshooting Guide

This guide helps you diagnose and resolve common issues with your n8n deployment on AKS.

## Quick Diagnostics

Run the validation script first:
```bash
./scripts/validate-deployment.sh <namespace> <environment>
```

## Common Issues

### 1. Pods Not Starting

**Symptoms:**
- Pods stuck in `Pending` or `ContainerCreating` state
- Pods showing `ImagePullBackOff` error

**Diagnosis:**
```bash
# Check pod status
kubectl get pods -n n8n
# Get detailed pod information
kubectl describe pod <pod-name> -n n8n
# Check pod logs
kubectl logs <pod-name> -n n8n
```

**Common Solutions:**
1. Image Pull Issues:
   ```bash
   # Verify image pull secrets
   kubectl get secrets -n n8n | grep docker
   # Check ACR access
   az aks check-acr --name <cluster-name> --resource-group <resource-group>
   ```

2. Resource Constraints:
   ```bash
   # Check node resources
   kubectl describe node
   # Check resource quotas
   kubectl describe resourcequota -n n8n
   ```

### 2. Database Connection Issues

**Symptoms:**
- n8n pods crash with database connection errors
- Logs show PostgreSQL connection timeouts

**Diagnosis:**
```bash
# Check PostgreSQL pod status
kubectl get pods -l app=postgres -n n8n
# Check PostgreSQL logs
kubectl logs -l app=postgres -n n8n
# Test database connection
kubectl exec -it <postgres-pod> -n n8n -- psql -U postgres -c "\l"
```

**Common Solutions:**
1. PostgreSQL Pod Issues:
   ```bash
   # Check PVC status
   kubectl get pvc -n n8n
   # Verify secrets
   kubectl get secret n8n-secrets -n n8n -o yaml
   ```

2. Network Issues:
   ```bash
   # Test network connectivity
   kubectl exec -it <n8n-pod> -n n8n -- nc -zv postgres 5432
   ```

### 3. Redis Connection Issues

**Symptoms:**
- n8n main or worker pods crash with Redis connection errors
- Workflows not being executed
- Queue mode not functioning properly

**Diagnosis:**
```bash
# Check Redis pod status
kubectl get pods -l app=redis -n n8n
# Check Redis logs
kubectl logs -l app=redis -n n8n
# Test Redis connectivity
kubectl exec -it <n8n-main-pod> -n n8n -- nc -zv redis 6379
kubectl exec -it <n8n-worker-pod> -n n8n -- nc -zv redis 6379
# Check Redis info
kubectl exec -it <redis-pod> -n n8n -- redis-cli info
```

**Common Solutions:**
1. Redis Pod Issues:
   ```bash
   # Check PVC status
   kubectl get pvc -n n8n | grep redis
   # Restart Redis pod
   kubectl delete pod <redis-pod> -n n8n
   # Check Redis configuration
   kubectl describe configmap redis-config -n n8n
   ```

2. Redis Connection Configuration:
   ```bash
   # Verify environment variables
   kubectl exec -it <n8n-main-pod> -n n8n -- env | grep REDIS
   kubectl exec -it <n8n-worker-pod> -n n8n -- env | grep REDIS
   # Check Redis service
   kubectl get svc redis -n n8n
   ```

3. Redis Performance Issues:
   ```bash
   # Check Redis memory usage
   kubectl exec -it <redis-pod> -n n8n -- redis-cli info memory
   # Check Redis client connections
   kubectl exec -it <redis-pod> -n n8n -- redis-cli info clients
   ```

### 4. Queue Mode Issues

**Symptoms:**
- Workflows not being executed
- Workers not picking up jobs
- Inconsistent execution behavior

**Diagnosis:**
```bash
# Check main instance logs
kubectl logs -l app=n8n-main -n n8n
# Check worker logs
kubectl logs -l app=n8n-worker -n n8n
# Check environment variables
kubectl exec -it <n8n-main-pod> -n n8n -- env | grep -E 'QUEUE|EXECUTIONS|REDIS'
kubectl exec -it <n8n-worker-pod> -n n8n -- env | grep -E 'QUEUE|EXECUTIONS|REDIS'
# Check Redis queue
kubectl exec -it <redis-pod> -n n8n -- redis-cli KEYS "bull:n8n-*"
```

**Common Solutions:**
1. Configuration Issues:
   ```bash
   # Verify execution mode
   kubectl exec -it <n8n-main-pod> -n n8n -- env | grep EXECUTIONS_MODE
   kubectl exec -it <n8n-worker-pod> -n n8n -- env | grep EXECUTIONS_MODE
   # Check encryption key consistency
   kubectl exec -it <n8n-main-pod> -n n8n -- env | grep N8N_ENCRYPTION_KEY | wc -c
   kubectl exec -it <n8n-worker-pod> -n n8n -- env | grep N8N_ENCRYPTION_KEY | wc -c
   ```

2. Worker Issues:
   ```bash
   # Restart worker pods
   kubectl delete pods -l app=n8n-worker -n n8n
   # Check worker health endpoint
   kubectl exec -it <n8n-worker-pod> -n n8n -- curl -s localhost:5678/healthz
   ```

3. Redis Queue Issues:
   ```bash
   # Check queue status
   kubectl exec -it <redis-pod> -n n8n -- redis-cli LLEN bull:n8n-queue:wait
   # Clear stuck queues (use with caution)
   kubectl exec -it <redis-pod> -n n8n -- redis-cli FLUSHDB
   ```

### 5. Ingress Problems

**Symptoms:**
- Unable to access n8n web interface
- SSL/TLS certificate errors
- 404 or 502 errors

**Diagnosis:**
```bash
# Check ingress status
kubectl get ingress -n n8n
# Check ingress controller logs
kubectl logs -n ingress-nginx -l app.kubernetes.io/name=ingress-nginx
# Verify TLS secret
kubectl get secret -n n8n | grep tls
```

**Common Solutions:**
1. DNS Issues:
   ```bash
   # Verify DNS resolution
   nslookup your-n8n-domain.com
   # Check external IP
   kubectl get service -n ingress-nginx
   ```

2. Certificate Issues:
   ```bash
   # Check cert-manager status
   kubectl get certificaterequest -n n8n
   kubectl get certificate -n n8n
   kubectl get challenge -n n8n
   ```

### 6. Scaling Issues

**Symptoms:**
- HPA not scaling pods
- Performance degradation under load
- Resource utilization alerts

**Diagnosis:**
```bash
# Check HPA status
kubectl get hpa -n n8n
kubectl describe hpa n8n-main-hpa -n n8n
kubectl describe hpa n8n-worker-hpa -n n8n
# Check metrics
kubectl top pods -n n8n
```

**Common Solutions:**
1. Metrics Issues:
   ```bash
   # Verify metrics server
   kubectl get apiservice v1beta1.metrics.k8s.io
   # Check metrics availability
   kubectl get --raw "/apis/metrics.k8s.io/v1beta1/nodes"
   ```

2. Resource Configuration:
   ```bash
   # Review resource settings
   kubectl get deployment n8n-main -n n8n -o yaml | grep -A 8 resources:
   kubectl get deployment n8n-worker -n n8n -o yaml | grep -A 8 resources:
   ```

### 7. Storage Issues

**Symptoms:**
- PVC stuck in Pending state
- Storage performance issues
- Backup/restore failures

**Diagnosis:**
```bash
# Check PVC status
kubectl get pvc -n n8n
kubectl describe pvc -n n8n
# Check storage class
kubectl get storageclass
```

**Common Solutions:**
1. PVC Issues:
   ```bash
   # Verify storage class
   kubectl describe storageclass
   # Check pod volume mounts
   kubectl describe pod <pod-name> -n n8n | grep -A 5 Volumes
   ```

2. Backup Issues:
   ```bash
   # Check backup job logs
   kubectl logs -l job-name=n8n-backup -n n8n
   # Verify backup storage
   az storage container list --account-name <storage-account>
   ```

## Performance Optimization

### CPU/Memory Issues
```bash
# Monitor resource usage
kubectl top pods -n n8n
# Check pod metrics history
kubectl get --raw "/apis/metrics.k8s.io/v1beta1/namespaces/n8n/pods" | jq
```

### Network Issues
```bash
# Check network policies
kubectl get networkpolicy -n n8n
# Monitor network metrics
kubectl exec -it <pod-name> -n n8n -- netstat -s
```

### Redis Performance
```bash
# Check Redis memory usage
kubectl exec -it <redis-pod> -n n8n -- redis-cli info memory
# Check Redis hit rate
kubectl exec -it <redis-pod> -n n8n -- redis-cli info stats | grep hit_rate
# Monitor Redis latency
kubectl exec -it <redis-pod> -n n8n -- redis-cli --latency
```

## Recovery Procedures

### 1. Pod Recovery
```bash
# Delete problematic pod (will be recreated)
kubectl delete pod <pod-name> -n n8n
# Scale deployment down and up
kubectl scale deployment n8n-main --replicas=0 -n n8n
kubectl scale deployment n8n-main --replicas=1 -n n8n
kubectl scale deployment n8n-worker --replicas=0 -n n8n
kubectl scale deployment n8n-worker --replicas=2 -n n8n
```

### 2. Database Recovery
```bash
# Restore from backup
./scripts/restore-db.sh <backup-name>
# Verify database
kubectl exec -it <postgres-pod> -n n8n -- psql -U postgres -c "SELECT COUNT(*) FROM workflows;"
```

### 3. Redis Recovery
```bash
# Restore Redis from backup
./scripts/restore-redis.sh <backup-name>
# Verify Redis
kubectl exec -it <redis-pod> -n n8n -- redis-cli PING
# Clear Redis data (use with caution)
kubectl exec -it <redis-pod> -n n8n -- redis-cli FLUSHALL
```

### 4. Complete Recovery
```bash
# Delete and recreate deployment
kubectl delete -f kubernetes/base/
kubectl apply -f kubernetes/base/
```

## Queue Mode Specific Troubleshooting

### 1. Verify Queue Mode Configuration
```bash
# Check main instance configuration
kubectl exec -it <n8n-main-pod> -n n8n -- env | grep -E 'EXECUTIONS_MODE|QUEUE_BULL_REDIS_HOST|QUEUE_BULL_REDIS_PORT'

# Check worker configuration
kubectl exec -it <n8n-worker-pod> -n n8n -- env | grep -E 'EXECUTIONS_MODE|QUEUE_BULL_REDIS_HOST|QUEUE_BULL_REDIS_PORT'

# Verify Redis connection
kubectl exec -it <n8n-main-pod> -n n8n -- nc -zv redis 6379
kubectl exec -it <n8n-worker-pod> -n n8n -- nc -zv redis 6379
```

### 2. Check Queue Status
```bash
# List all queues
kubectl exec -it <redis-pod> -n n8n -- redis-cli KEYS "bull:n8n-*"

# Check waiting jobs
kubectl exec -it <redis-pod> -n n8n -- redis-cli LLEN bull:n8n-queue:wait

# Check active jobs
kubectl exec -it <redis-pod> -n n8n -- redis-cli LLEN bull:n8n-queue:active

# Check completed jobs
kubectl exec -it <redis-pod> -n n8n -- redis-cli LLEN bull:n8n-queue:completed

# Check failed jobs
kubectl exec -it <redis-pod> -n n8n -- redis-cli LLEN bull:n8n-queue:failed
```

### 3. Restart Queue Processing
```bash
# Restart main instance
kubectl rollout restart deployment n8n-main -n n8n

# Restart worker instances
kubectl rollout restart deployment n8n-worker -n n8n

# Restart Redis (use with caution)
kubectl rollout restart deployment redis -n n8n
```

## Getting Help

If you're still experiencing issues:

1. Gather diagnostics:
   ```bash
   ./scripts/collect-diagnostics.sh <namespace>
   ```

2. Check logs:
   ```bash
   kubectl logs -l app=n8n-main -n n8n --tail=1000 > n8n-main-logs.txt
   kubectl logs -l app=n8n-worker -n n8n --tail=1000 > n8n-worker-logs.txt
   kubectl logs -l app=redis -n n8n --tail=1000 > redis-logs.txt
   ```

3. Review events:
   ```bash
   kubectl get events -n n8n --sort-by='.lastTimestamp'
   ```

4. Open an issue with:
   - Diagnostic output
   - Relevant logs
   - Steps to reproduce
   - Environment details 