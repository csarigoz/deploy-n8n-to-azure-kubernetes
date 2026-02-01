# Backup and Disaster Recovery for n8n on AKS

This document outlines the backup and disaster recovery procedures for your n8n deployment on Azure Kubernetes Service.

## Automated Cleanup

The deployment includes an automated cleanup job that runs hourly to prevent disk space issues:

```yaml
schedule: "0 * * * *"  # Every hour
```

The cleanup job:
- Maintains the last 30 binary data files
- Cleans up temporary files
- Logs all cleanup operations

## Database Backups

### PostgreSQL Backup Strategy

1. Create a backup script:
   ```bash
   #!/bin/bash
   TIMESTAMP=$(date +%Y%m%d_%H%M%S)
   BACKUP_DIR="/backups"
   
   # Get PostgreSQL pod name
   POSTGRES_POD=$(kubectl get pod -n n8n -l app=postgres -o jsonpath="{.items[0].metadata.name}")
   
   # Create backup
   kubectl exec -n n8n $POSTGRES_POD -- pg_dump -U postgres n8n > $BACKUP_DIR/n8n_db_$TIMESTAMP.sql
   
   # Compress backup
   gzip $BACKUP_DIR/n8n_db_$TIMESTAMP.sql
   
   # Clean up old backups (keep last 7 days)
   find $BACKUP_DIR -name "n8n_db_*.sql.gz" -mtime +7 -delete
   ```

2. Create a CronJob for automated backups:
   ```yaml
   apiVersion: batch/v1
   kind: CronJob
   metadata:
     name: n8n-db-backup
     namespace: n8n
   spec:
     schedule: "0 0 * * *"  # Daily at midnight
     jobTemplate:
       spec:
         template:
           spec:
             containers:
             - name: backup
               image: bitnami/kubectl:latest
               command: ["/bin/sh", "/scripts/backup.sh"]
               volumeMounts:
               - name: backup-script
                 mountPath: /scripts
               - name: backup-storage
                 mountPath: /backups
             volumes:
             - name: backup-script
               configMap:
                 name: backup-script
                 defaultMode: 0755
             - name: backup-storage
               persistentVolumeClaim:
                 claimName: backup-storage
             restartPolicy: OnFailure
   ```

## Redis Backups

### Redis Backup Strategy

Redis is used as a message broker for n8n queue mode. Proper backup ensures workflow execution data is not lost.

1. Enable Redis RDB Persistence:
   ```yaml
   apiVersion: v1
   kind: ConfigMap
   metadata:
     name: redis-config
     namespace: n8n
   data:
     redis.conf: |
       dir /data
       appendonly yes
       appendfsync everysec
       save 900 1
       save 300 10
       save 60 10000
   ```

2. Create a Redis Backup Script:
   ```bash
   #!/bin/bash
   TIMESTAMP=$(date +%Y%m%d_%H%M%S)
   BACKUP_DIR="/backups/redis"
   
   # Get Redis pod name
   REDIS_POD=$(kubectl get pod -n n8n -l app=redis -o jsonpath="{.items[0].metadata.name}")
   
   # Create backup directory
   mkdir -p $BACKUP_DIR
   
   # Trigger Redis SAVE command
   kubectl exec -n n8n $REDIS_POD -- redis-cli SAVE
   
   # Copy dump.rdb file
   kubectl cp n8n/$REDIS_POD:/data/dump.rdb $BACKUP_DIR/redis_dump_$TIMESTAMP.rdb
   
   # Clean up old backups (keep last 7 days)
   find $BACKUP_DIR -name "redis_dump_*.rdb" -mtime +7 -delete
   ```

3. Create a CronJob for Redis backups:
   ```yaml
   apiVersion: batch/v1
   kind: CronJob
   metadata:
     name: redis-backup
     namespace: n8n
   spec:
     schedule: "0 1 * * *"  # Daily at 1 AM
     jobTemplate:
       spec:
         template:
           spec:
             containers:
             - name: backup
               image: bitnami/kubectl:latest
               command: ["/bin/sh", "/scripts/redis-backup.sh"]
               volumeMounts:
               - name: backup-script
                 mountPath: /scripts
               - name: backup-storage
                 mountPath: /backups
             volumes:
             - name: backup-script
               configMap:
                 name: redis-backup-script
                 defaultMode: 0755
             - name: backup-storage
               persistentVolumeClaim:
                 claimName: backup-storage
             restartPolicy: OnFailure
   ```

## Coordinated Backups for Queue Mode

For n8n running in queue mode, it's critical to maintain consistency between Redis and PostgreSQL backups:

1. Create a coordinated backup script:
   ```bash
   #!/bin/bash
   TIMESTAMP=$(date +%Y%m%d_%H%M%S)
   BACKUP_DIR="/backups"
   
   # Get pod names
   POSTGRES_POD=$(kubectl get pod -n n8n -l app=postgres -o jsonpath="{.items[0].metadata.name}")
   REDIS_POD=$(kubectl get pod -n n8n -l app=redis -o jsonpath="{.items[0].metadata.name}")
   
   # Create backup directories
   mkdir -p $BACKUP_DIR/postgres
   mkdir -p $BACKUP_DIR/redis
   
   # Backup PostgreSQL
   kubectl exec -n n8n $POSTGRES_POD -- pg_dump -U postgres n8n > $BACKUP_DIR/postgres/n8n_db_$TIMESTAMP.sql
   gzip $BACKUP_DIR/postgres/n8n_db_$TIMESTAMP.sql
   
   # Backup Redis
   kubectl exec -n n8n $REDIS_POD -- redis-cli SAVE
   kubectl cp n8n/$REDIS_POD:/data/dump.rdb $BACKUP_DIR/redis/redis_dump_$TIMESTAMP.rdb
   
   # Create a manifest file to track related backups
   echo "PostgreSQL: n8n_db_$TIMESTAMP.sql.gz" > $BACKUP_DIR/manifest_$TIMESTAMP.txt
   echo "Redis: redis_dump_$TIMESTAMP.rdb" >> $BACKUP_DIR/manifest_$TIMESTAMP.txt
   
   # Clean up old backups (keep last 7 days)
   find $BACKUP_DIR/postgres -name "n8n_db_*.sql.gz" -mtime +7 -delete
   find $BACKUP_DIR/redis -name "redis_dump_*.rdb" -mtime +7 -delete
   find $BACKUP_DIR -name "manifest_*.txt" -mtime +7 -delete
   ```

2. Create a CronJob for coordinated backups:
   ```yaml
   apiVersion: batch/v1
   kind: CronJob
   metadata:
     name: n8n-coordinated-backup
     namespace: n8n
   spec:
     schedule: "0 2 * * *"  # Daily at 2 AM
     jobTemplate:
       spec:
         template:
           spec:
             containers:
             - name: backup
               image: bitnami/kubectl:latest
               command: ["/bin/sh", "/scripts/coordinated-backup.sh"]
               volumeMounts:
               - name: backup-script
                 mountPath: /scripts
               - name: backup-storage
                 mountPath: /backups
             volumes:
             - name: backup-script
               configMap:
                 name: coordinated-backup-script
                 defaultMode: 0755
             - name: backup-storage
               persistentVolumeClaim:
                 claimName: backup-storage
             restartPolicy: OnFailure
   ```

## Persistent Volume Snapshots

### Creating Volume Snapshots

1. Create a VolumeSnapshotClass:
   ```yaml
   apiVersion: snapshot.storage.k8s.io/v1
   kind: VolumeSnapshotClass
   metadata:
     name: azure-disk-snapshot
   driver: disk.csi.azure.com
   deletionPolicy: Retain
   ```

2. Create snapshots:
   ```yaml
   apiVersion: snapshot.storage.k8s.io/v1
   kind: VolumeSnapshot
   metadata:
     name: postgres-data-snapshot
     namespace: n8n
   spec:
     volumeSnapshotClassName: azure-disk-snapshot
     source:
       persistentVolumeClaimName: postgres-data
   ```

### Automated Snapshot Schedule

Create a CronJob for automated snapshots:
```yaml
apiVersion: batch/v1
kind: CronJob
metadata:
  name: volume-snapshot
  namespace: n8n
spec:
  schedule: "0 1 * * *"  # Daily at 1 AM
  jobTemplate:
    spec:
      template:
        spec:
          containers:
          - name: snapshot
            image: bitnami/kubectl:latest
            command:
            - /bin/sh
            - -c
            - |
              TIMESTAMP=$(date +%Y%m%d-%H%M%S)
              cat <<EOF | kubectl apply -f -
              apiVersion: snapshot.storage.k8s.io/v1
              kind: VolumeSnapshot
              metadata:
                name: postgres-data-snapshot-$TIMESTAMP
                namespace: n8n
              spec:
                volumeSnapshotClassName: azure-disk-snapshot
                source:
                  persistentVolumeClaimName: postgres-data
              EOF
              
              # Also create Redis data snapshot for queue mode
              cat <<EOF | kubectl apply -f -
              apiVersion: snapshot.storage.k8s.io/v1
              kind: VolumeSnapshot
              metadata:
                name: redis-data-snapshot-$TIMESTAMP
                namespace: n8n
              spec:
                volumeSnapshotClassName: azure-disk-snapshot
                source:
                  persistentVolumeClaimName: redis-data
              EOF
          serviceAccountName: snapshot-creator
          restartPolicy: OnFailure
```

## Disaster Recovery

### Recovery Procedures

1. Database Recovery:
   ```bash
   # Get the latest backup
   LATEST_BACKUP=$(ls -t /backups/postgres/n8n_db_*.sql.gz | head -1)
   
   # Decompress
   gunzip -c $LATEST_BACKUP > /tmp/restore.sql
   
   # Restore to PostgreSQL
   kubectl exec -i -n n8n $(kubectl get pod -n n8n -l app=postgres -o jsonpath="{.items[0].metadata.name}") \
     -- psql -U postgres n8n < /tmp/restore.sql
   ```

2. Redis Recovery:
   ```bash
   # Get the latest Redis backup
   LATEST_REDIS_BACKUP=$(ls -t /backups/redis/redis_dump_*.rdb | head -1)
   
   # Get Redis pod name
   REDIS_POD=$(kubectl get pod -n n8n -l app=redis -o jsonpath="{.items[0].metadata.name}")
   
   # Stop Redis server
   kubectl exec -n n8n $REDIS_POD -- redis-cli SHUTDOWN SAVE
   
   # Copy backup to Redis pod
   kubectl cp $LATEST_REDIS_BACKUP n8n/$REDIS_POD:/data/dump.rdb
   
   # Restart Redis pod
   kubectl delete pod -n n8n $REDIS_POD
   ```

3. Coordinated Recovery for Queue Mode:
   ```bash
   # Find the latest manifest file
   LATEST_MANIFEST=$(ls -t /backups/manifest_*.txt | head -1)
   
   # Extract backup filenames
   PG_BACKUP=$(grep PostgreSQL $LATEST_MANIFEST | cut -d' ' -f2)
   REDIS_BACKUP=$(grep Redis $LATEST_MANIFEST | cut -d' ' -f2)
   
   # Restore PostgreSQL
   gunzip -c /backups/postgres/$PG_BACKUP > /tmp/restore.sql
   kubectl exec -i -n n8n $(kubectl get pod -n n8n -l app=postgres -o jsonpath="{.items[0].metadata.name}") \
     -- psql -U postgres n8n < /tmp/restore.sql
   
   # Restore Redis
   REDIS_POD=$(kubectl get pod -n n8n -l app=redis -o jsonpath="{.items[0].metadata.name}")
   kubectl exec -n n8n $REDIS_POD -- redis-cli SHUTDOWN SAVE
   kubectl cp /backups/redis/$REDIS_BACKUP n8n/$REDIS_POD:/data/dump.rdb
   kubectl delete pod -n n8n $REDIS_POD
   
   # Restart n8n pods to reconnect to restored services
   kubectl rollout restart deployment n8n-main -n n8n
   kubectl rollout restart deployment n8n-worker -n n8n
   ```

4. Volume Recovery from Snapshot:
   ```yaml
   apiVersion: v1
   kind: PersistentVolumeClaim
   metadata:
     name: postgres-data-restored
     namespace: n8n
   spec:
     dataSource:
       name: postgres-data-snapshot-20240225-010000
       kind: VolumeSnapshot
       apiGroup: snapshot.storage.k8s.io
     accessModes:
       - ReadWriteOnce
     resources:
       requests:
         storage: 100Gi
     storageClassName: managed-premium
   ```

### Recovery Testing

Regular recovery testing is crucial:

1. Schedule monthly recovery tests
2. Document recovery time objectives (RTO)
3. Verify data integrity after recovery
4. Update procedures based on test results

## Best Practices

1. Regular Backup Verification
   - Test backup integrity weekly
   - Perform test restores monthly
   - Document verification results

2. Retention Policy
   - Database backups: 7 days
   - Redis backups: 7 days
   - Volume snapshots: 30 days
   - Binary data: 30 most recent files

3. Monitoring
   - Monitor backup job success
   - Alert on backup failures
   - Track backup size trends

4. Documentation
   - Keep detailed recovery procedures
   - Document all backup configurations
   - Maintain change log

5. Security
   - Encrypt backups at rest
   - Secure backup access credentials
   - Regular security audits

6. Queue Mode Considerations
   - Ensure Redis and PostgreSQL are backed up together
   - Test recovery of both systems together
   - Verify queue functionality after recovery
   - Use coordinated backups to maintain consistency between Redis and PostgreSQL
   - Test worker reconnection after recovery 