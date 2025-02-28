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
          serviceAccountName: snapshot-creator
          restartPolicy: OnFailure
```

## Disaster Recovery

### Recovery Procedures

1. Database Recovery:
   ```bash
   # Get the latest backup
   LATEST_BACKUP=$(ls -t /backups/n8n_db_*.sql.gz | head -1)
   
   # Decompress
   gunzip -c $LATEST_BACKUP > /tmp/restore.sql
   
   # Restore to PostgreSQL
   kubectl exec -i -n n8n $(kubectl get pod -n n8n -l app=postgres -o jsonpath="{.items[0].metadata.name}") \
     -- psql -U postgres n8n < /tmp/restore.sql
   ```

2. Volume Recovery from Snapshot:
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