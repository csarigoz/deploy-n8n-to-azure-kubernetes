#!/bin/bash

# Set error handling
set -euo pipefail
trap 'echo "Error on line $LINENO"' ERR

# Create a timestamp for the backup
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
BACKUP_DIR="backups/backup_${TIMESTAMP}"

# Create backup directory
mkdir -p "${BACKUP_DIR}"
cd "${BACKUP_DIR}"

echo "Starting backup of n8n namespace resources..."

# Function to safely export resources
export_resource() {
    local resource=$1
    local filename=$2
    local extra_args=${3:-}
    
    echo "Exporting ${resource}..."
    if [[ "${resource}" == *"/"* ]] || [[ "${resource}" == "namespace"* ]]; then
        kubectl get "${resource}" -o yaml ${extra_args} > "${filename}" 2>/dev/null || \
        echo "No ${resource} found"
    else
        kubectl get "${resource}" -n n8n -o yaml ${extra_args} > "${filename}" 2>/dev/null || \
        echo "No ${resource} found in namespace n8n"
    fi
}

# Function to backup individual resources
backup_individual_resource() {
    local resource_type=$1
    local resource_name=$2
    local output_file=$3
    
    echo "Backing up individual ${resource_type}/${resource_name}..."
    kubectl get ${resource_type} ${resource_name} -n n8n -o yaml > "${output_file}" 2>/dev/null || \
    echo "No ${resource_type}/${resource_name} found"
}

# First export namespace
echo "Exporting n8n namespace..."
kubectl get namespace n8n -o yaml > namespace.yaml || echo "Namespace n8n not found"

# Core Resources
export_resource "deployments" "deployments.yaml"
backup_individual_resource "deployment" "n8n-main" "n8n-main-deployment.yaml"
backup_individual_resource "deployment" "n8n-worker" "n8n-worker-deployment.yaml"
backup_individual_resource "deployment" "postgres" "postgres-deployment.yaml"
backup_individual_resource "deployment" "redis" "redis-deployment.yaml"

# Individual CronJobs
backup_individual_resource "cronjob" "n8n-binary-cleanup" "n8n-binary-cleanup-cronjob.yaml"

# Individual HPAs
backup_individual_resource "horizontalpodautoscaler" "n8n-main-hpa" "n8n-main-hpa.yaml"
backup_individual_resource "horizontalpodautoscaler" "n8n-worker-hpa" "n8n-worker-hpa.yaml"

# Individual PVCs
backup_individual_resource "persistentvolumeclaim" "n8n-data" "n8n-data-pvc.yaml"
backup_individual_resource "persistentvolumeclaim" "n8n-files" "n8n-files-pvc.yaml"
backup_individual_resource "persistentvolumeclaim" "postgres-data" "postgres-data-pvc.yaml"
backup_individual_resource "persistentvolumeclaim" "redis-data" "redis-data-pvc.yaml"

# Individual Services
backup_individual_resource "service" "n8n" "n8n-service.yaml"
backup_individual_resource "service" "postgres-service" "postgres-service.yaml"
backup_individual_resource "service" "redis" "redis-service.yaml"

# Individual ConfigMaps and Secrets
backup_individual_resource "configmap" "postgres-init" "postgres-init-configmap.yaml"
backup_individual_resource "configmap" "redis-config" "redis-config.yaml"
backup_individual_resource "secret" "n8n-secret" "n8n-secret.yaml"
backup_individual_resource "secret" "postgres-secret" "postgres-secret.yaml"
backup_individual_resource "secret" "redis-secret" "redis-secret.yaml"

# Individual Ingress
backup_individual_resource "ingress" "n8n-ingress" "n8n-ingress.yaml"

# Workload Resources
export_resource "pods" "pods.yaml"
export_resource "replicasets" "replicasets.yaml"
export_resource "cronjobs" "cronjobs.yaml"
export_resource "jobs" "jobs.yaml"

# Configuration Resources
export_resource "configmaps" "configmaps.yaml"
export_resource "secrets" "secrets.yaml"

# Networking Resources
export_resource "services" "services.yaml"
export_resource "endpoints" "endpoints.yaml"
export_resource "ingresses" "ingresses.yaml"
kubectl get ingressclass -o yaml > ingressclass.yaml || echo "No ingressclass found"

# Storage Resources
export_resource "persistentvolumeclaims" "pvcs.yaml"
kubectl get persistentvolumes -o yaml > pvs.yaml || echo "No persistent volumes found"
kubectl get storageclasses -o yaml > storageclasses.yaml || echo "No storage classes found"

# Autoscaling Resources
export_resource "horizontalpodautoscalers" "hpa.yaml"

# RBAC and Security Resources
export_resource "serviceaccounts" "serviceaccounts.yaml"

# Cert-manager Resources
export_resource "certificates.cert-manager.io" "certificates.yaml"
export_resource "certificaterequests.cert-manager.io" "certificaterequests.yaml"
kubectl get clusterissuers.cert-manager.io -o yaml > clusterissuer.yaml || echo "No cluster issuers found"

# Node and Cluster Information
echo "Gathering node information..."
kubectl describe nodes > nodes-info.txt || echo "Could not get node information"
kubectl cluster-info dump > cluster-info.txt || echo "Could not get cluster information"

# Resource Usage Information
echo "Gathering resource usage information..."
kubectl top pods -n n8n > pod-resources.txt || echo "Could not get pod resource usage"
kubectl top nodes > node-resources.txt || echo "Could not get node resource usage"

# Redis Queue Information
echo "Gathering Redis queue information..."
REDIS_POD=$(kubectl get pod -n n8n -l app=redis -o jsonpath="{.items[0].metadata.name}" 2>/dev/null)
if [ -n "$REDIS_POD" ]; then
    echo "Exporting Redis queue keys..."
    kubectl exec -n n8n $REDIS_POD -- redis-cli KEYS "bull:n8n-*" > redis-queue-keys.txt 2>/dev/null || echo "Could not get Redis queue keys"
    
    echo "Exporting Redis queue statistics..."
    {
        echo "Redis Queue Statistics:"
        echo "----------------------"
        echo "Waiting jobs:"
        kubectl exec -n n8n $REDIS_POD -- redis-cli LLEN bull:n8n-queue:wait 2>/dev/null || echo "N/A"
        echo "Active jobs:"
        kubectl exec -n n8n $REDIS_POD -- redis-cli LLEN bull:n8n-queue:active 2>/dev/null || echo "N/A"
        echo "Completed jobs:"
        kubectl exec -n n8n $REDIS_POD -- redis-cli LLEN bull:n8n-queue:completed 2>/dev/null || echo "N/A"
        echo "Failed jobs:"
        kubectl exec -n n8n $REDIS_POD -- redis-cli LLEN bull:n8n-queue:failed 2>/dev/null || echo "N/A"
        echo "Delayed jobs:"
        kubectl exec -n n8n $REDIS_POD -- redis-cli LLEN bull:n8n-queue:delayed 2>/dev/null || echo "N/A"
        echo "----------------------"
        echo "Redis Memory Usage:"
        kubectl exec -n n8n $REDIS_POD -- redis-cli INFO memory | grep used_memory 2>/dev/null || echo "N/A"
    } > redis-queue-stats.txt
    
    # Backup Redis data if possible
    echo "Creating Redis data snapshot..."
    kubectl exec -n n8n $REDIS_POD -- redis-cli SAVE 2>/dev/null || echo "Could not create Redis snapshot"
    
    # Try to copy Redis dump.rdb if possible
    echo "Copying Redis dump.rdb..."
    kubectl cp n8n/$REDIS_POD:/data/dump.rdb ./redis-dump.rdb 2>/dev/null || echo "Could not copy Redis dump.rdb"
fi

# Create a summary file
echo "Creating backup summary..."
{
    echo "Backup created on: $(date)"
    echo "Kubernetes cluster context: $(kubectl config current-context)"
    echo "Namespace: n8n"
    echo -e "\nFiles included in backup:"
    ls -lh | awk '{print $9, "(" $5 ")"}'
    echo -e "\nPod Status:"
    kubectl get pods -n n8n
    echo -e "\nHorizontal Pod Autoscalers:"
    kubectl get hpa -n n8n
    echo -e "\nCronJobs:"
    kubectl get cronjobs -n n8n
    echo -e "\nPersistent Volume Claims:"
    kubectl get pvc -n n8n
    echo -e "\nServices:"
    kubectl get services -n n8n
    echo -e "\nDeployments:"
    kubectl get deployments -n n8n
    echo -e "\nSecrets:"
    kubectl get secrets -n n8n
    echo -e "\nConfigMaps:"
    kubectl get configmaps -n n8n
    echo -e "\nCertificates:"
    kubectl get certificates -n n8n
    echo -e "\nIngress:"
    kubectl get ingress -n n8n
    echo -e "\nResource Usage:"
    echo "Pod Resources:"
    kubectl top pods -n n8n
    echo -e "\nNode Resources:"
    kubectl top nodes
    
    # Add queue mode specific information
    echo -e "\nQueue Mode Configuration:"
    echo "Main Instance Environment Variables:"
    kubectl exec -n n8n $(kubectl get pod -n n8n -l app=n8n-main -o jsonpath="{.items[0].metadata.name}" 2>/dev/null) -- env | grep -E 'QUEUE|EXECUTIONS|REDIS' 2>/dev/null || echo "N/A"
    echo -e "\nWorker Instance Environment Variables:"
    kubectl exec -n n8n $(kubectl get pod -n n8n -l app=n8n-worker -o jsonpath="{.items[0].metadata.name}" 2>/dev/null) -- env | grep -E 'QUEUE|EXECUTIONS|REDIS' 2>/dev/null || echo "N/A"
    
    # Add Redis information if available
    if [ -f "redis-queue-stats.txt" ]; then
        echo -e "\nRedis Queue Statistics:"
        cat redis-queue-stats.txt
    fi
} > backup-summary.txt

# Create restore script
cat > restore.sh << 'EOF'
#!/bin/bash
set -euo pipefail

# Apply resources in the correct order
echo "Restoring n8n configuration..."

# Create namespace first
kubectl apply -f namespace.yaml

# Storage resources
echo "Applying storage resources..."
kubectl apply -f storageclasses.yaml 2>/dev/null || true
kubectl apply -f pvs.yaml 2>/dev/null || true
kubectl apply -f pvcs.yaml 2>/dev/null || true

# Configuration resources
echo "Applying configuration resources..."
kubectl apply -f configmaps.yaml 2>/dev/null || true
kubectl apply -f secrets.yaml 2>/dev/null || true
kubectl apply -f serviceaccounts.yaml 2>/dev/null || true

# Core resources
echo "Applying core resources..."
kubectl apply -f services.yaml 2>/dev/null || true
kubectl apply -f deployments.yaml 2>/dev/null || true
kubectl apply -f cronjobs.yaml 2>/dev/null || true

# Networking resources
echo "Applying networking resources..."
kubectl apply -f ingresses.yaml 2>/dev/null || true

# Cert-manager resources
echo "Applying cert-manager resources..."
kubectl apply -f clusterissuer.yaml 2>/dev/null || true
kubectl apply -f certificates.yaml 2>/dev/null || true

# Autoscaling resources
echo "Applying autoscaling resources..."
kubectl apply -f hpa.yaml 2>/dev/null || true

echo "Waiting for deployments to be ready..."
kubectl rollout status deployment/n8n-main -n n8n || echo "n8n-main deployment not found"
kubectl rollout status deployment/n8n-worker -n n8n || echo "n8n-worker deployment not found"
kubectl rollout status deployment/postgres -n n8n || echo "postgres deployment not found"
kubectl rollout status deployment/redis -n n8n || echo "redis deployment not found"

# Restore Redis data if available
if [ -f "redis-dump.rdb" ]; then
    echo "Restoring Redis data..."
    REDIS_POD=$(kubectl get pod -n n8n -l app=redis -o jsonpath="{.items[0].metadata.name}" 2>/dev/null)
    if [ -n "$REDIS_POD" ]; then
        # Wait for Redis to be ready
        echo "Waiting for Redis to be ready..."
        kubectl wait --for=condition=ready pod -l app=redis -n n8n --timeout=120s
        
        # Stop Redis server
        echo "Stopping Redis server..."
        kubectl exec -n n8n $REDIS_POD -- redis-cli SHUTDOWN SAVE || true
        
        # Wait for Redis to restart
        sleep 10
        
        # Get new Redis pod name
        REDIS_POD=$(kubectl get pod -n n8n -l app=redis -o jsonpath="{.items[0].metadata.name}" 2>/dev/null)
        
        # Copy dump.rdb to Redis pod
        echo "Copying Redis data..."
        kubectl cp redis-dump.rdb n8n/$REDIS_POD:/data/dump.rdb
        
        # Restart Redis pod to load the data
        echo "Restarting Redis pod..."
        kubectl delete pod -n n8n $REDIS_POD
        
        # Wait for Redis to be ready again
        echo "Waiting for Redis to be ready again..."
        kubectl wait --for=condition=ready pod -l app=redis -n n8n --timeout=120s
    else
        echo "Redis pod not found, skipping Redis data restore"
    fi
fi

echo "Restore completed successfully!"
EOF
chmod +x restore.sh

echo "Backup completed successfully!"
echo "Backup files are located in: ${BACKUP_DIR}"
echo "See backup-summary.txt for details"
echo "Use restore.sh script to restore the backup"