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

### 3. Ingress Problems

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

### 4. Scaling Issues

**Symptoms:**
- HPA not scaling pods
- Performance degradation under load
- Resource utilization alerts

**Diagnosis:**
```bash
# Check HPA status
kubectl get hpa -n n8n
kubectl describe hpa n8n-hpa -n n8n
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
   kubectl get deployment n8n -n n8n -o yaml | grep -A 8 resources:
   ```

### 5. Storage Issues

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

## Recovery Procedures

### 1. Pod Recovery
```bash
# Delete problematic pod (will be recreated)
kubectl delete pod <pod-name> -n n8n
# Scale deployment down and up
kubectl scale deployment n8n --replicas=0 -n n8n
kubectl scale deployment n8n --replicas=2 -n n8n
```

### 2. Database Recovery
```bash
# Restore from backup
./scripts/restore-db.sh <backup-name>
# Verify database
kubectl exec -it <postgres-pod> -n n8n -- psql -U postgres -c "SELECT COUNT(*) FROM workflows;"
```

### 3. Complete Recovery
```bash
# Delete and recreate deployment
kubectl delete -f kubernetes/base/
kubectl apply -f kubernetes/base/
```

## Getting Help

If you're still experiencing issues:

1. Gather diagnostics:
   ```bash
   ./scripts/collect-diagnostics.sh <namespace>
   ```

2. Check logs:
   ```bash
   kubectl logs -l service=n8n -n n8n --tail=1000 > n8n-logs.txt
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