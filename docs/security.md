# Security Best Practices for n8n on AKS

This document outlines security best practices for your n8n deployment on Azure Kubernetes Service.

## Network Security

### Ingress Configuration

1. TLS Configuration:
   ```yaml
   annotations:
     cert-manager.io/cluster-issuer: letsencrypt-prod
     nginx.ingress.kubernetes.io/ssl-redirect: "true"
   ```

2. Network Policies:
   ```yaml
   apiVersion: networking.k8s.io/v1
   kind: NetworkPolicy
   metadata:
     name: n8n-network-policy
     namespace: n8n
   spec:
     podSelector:
       matchLabels:
         service: n8n
     policyTypes:
     - Ingress
     - Egress
     ingress:
     - from:
       - namespaceSelector:
           matchLabels:
             name: ingress-nginx
       ports:
       - protocol: TCP
         port: 5678
     egress:
     - to:
       - podSelector:
           matchLabels:
             app: postgres
       ports:
       - protocol: TCP
         port: 5432
     - to:
       - podSelector:
           matchLabels:
             app: redis
       ports:
       - protocol: TCP
         port: 6379
     - to:
       - namespaceSelector: {}
         podSelector: {}
       ports:
       - protocol: TCP
         port: 53
       - protocol: UDP
         port: 53
   ```

### Redis Security

For queue mode, Redis security is critical as it handles workflow execution data:

1. Redis Network Policy:
   ```yaml
   apiVersion: networking.k8s.io/v1
   kind: NetworkPolicy
   metadata:
     name: redis-network-policy
     namespace: n8n
   spec:
     podSelector:
       matchLabels:
         app: redis
     policyTypes:
     - Ingress
     - Egress
     ingress:
     - from:
       - podSelector:
           matchLabels:
             app: n8n-main
       - podSelector:
           matchLabels:
             app: n8n-worker
       ports:
       - protocol: TCP
         port: 6379
     egress:
     - to:
       - namespaceSelector: {}
         podSelector: {}
       ports:
       - protocol: TCP
         port: 53
       - protocol: UDP
         port: 53
   ```

2. Redis Authentication:
   ```yaml
   apiVersion: v1
   kind: Secret
   metadata:
     name: redis-secret
     namespace: n8n
   type: Opaque
   data:
     redis-password: <base64-encoded-password>
   ```

3. Redis Configuration:
   ```yaml
   apiVersion: v1
   kind: ConfigMap
   metadata:
     name: redis-config
     namespace: n8n
   data:
     redis.conf: |
       requirepass ${REDIS_PASSWORD}
       protected-mode yes
       maxmemory 1gb
       maxmemory-policy allkeys-lru
   ```

## Secret Management

1. Use Kubernetes Secrets:
   - Store sensitive data in Kubernetes secrets
   - Use base64 encoding
   - Rotate secrets regularly

2. Azure Key Vault Integration:
   ```yaml
   apiVersion: secrets-store.csi.x-k8s.io/v1
   kind: SecretProviderClass
   metadata:
     name: azure-kvname
     namespace: n8n
   spec:
     provider: azure
     parameters:
       usePodIdentity: "true"
       keyvaultName: "<key-vault-name>"
       objects: |
         array:
           - |
             objectName: n8n-encryption-key
             objectType: secret
             objectVersion: ""
           - |
             objectName: redis-password
             objectType: secret
             objectVersion: ""
   ```

## Pod Security

1. Security Context:
   ```yaml
   securityContext:
     runAsUser: 1000
     runAsGroup: 1000
     fsGroup: 1000
     allowPrivilegeEscalation: false
     capabilities:
       drop:
         - ALL
   ```

2. Pod Security Policies:
   ```yaml
   apiVersion: policy/v1beta1
   kind: PodSecurityPolicy
   metadata:
     name: n8n-psp
   spec:
     privileged: false
     seLinux:
       rule: RunAsAny
     supplementalGroups:
       rule: MustRunAs
       ranges:
         - min: 1000
           max: 2000
     runAsUser:
       rule: MustRunAsNonRoot
     fsGroup:
       rule: MustRunAs
       ranges:
         - min: 1000
           max: 2000
     volumes:
     - 'configMap'
     - 'emptyDir'
     - 'persistentVolumeClaim'
     - 'secret'
   ```

## RBAC Configuration

1. Service Account:
   ```yaml
   apiVersion: v1
   kind: ServiceAccount
   metadata:
     name: n8n-sa
     namespace: n8n
   ```

2. Role and RoleBinding:
   ```yaml
   apiVersion: rbac.authorization.k8s.io/v1
   kind: Role
   metadata:
     name: n8n-role
     namespace: n8n
   rules:
   - apiGroups: [""]
     resources: ["secrets"]
     verbs: ["get"]
   ---
   apiVersion: rbac.authorization.k8s.io/v1
   kind: RoleBinding
   metadata:
     name: n8n-role-binding
     namespace: n8n
   subjects:
   - kind: ServiceAccount
     name: n8n-sa
     namespace: n8n
   roleRef:
     kind: Role
     name: n8n-role
     apiGroup: rbac.authorization.k8s.io
   ```

## Data Encryption

1. Data at Rest:
   - Use Azure Disk Encryption
   - Enable encryption for PostgreSQL data
   - Encrypt secrets using Azure Key Vault
   - Enable Redis data encryption

2. Data in Transit:
   - Enable TLS for all communications
   - Use internal service DNS names
   - Configure mutual TLS where possible
   - Consider enabling Redis TLS

## High Availability Security Considerations

1. Pod Disruption Budgets:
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

   - Ensures service availability during maintenance
   - Prevents unauthorized disruption of services
   - Protects against accidental pod evictions

2. Graceful Shutdown Security:
   ```yaml
   # Environment variable
   - name: N8N_GRACEFUL_SHUTDOWN_TIMEOUT
     value: "60"
   
   # Pod specification
   terminationGracePeriodSeconds: 90
   ```

   - Prevents workflow data loss during termination
   - Ensures proper cleanup of sensitive operations
   - Allows secure handling of in-progress executions
   - Prevents potential data corruption

3. RBAC for Pod Eviction:
   ```yaml
   apiVersion: rbac.authorization.k8s.io/v1
   kind: Role
   metadata:
     name: pod-eviction-role
     namespace: n8n
   rules:
   - apiGroups: [""]
     resources: ["pods"]
     verbs: ["get", "delete"]
   - apiGroups: ["policy"]
     resources: ["poddisruptionbudgets"]
     verbs: ["get"]
   ```

   - Restrict who can evict pods
   - Ensure PDBs are respected
   - Prevent unauthorized disruptions

## Queue Mode Security Considerations

1. Encryption Key Consistency:
   - Ensure the same encryption key is used across all n8n instances
   - Store the encryption key securely in Kubernetes secrets or Azure Key Vault

2. Redis Data Protection:
   - Enable Redis persistence to prevent data loss
   - Configure Redis authentication
   - Implement network policies to restrict Redis access
   - Consider Redis TLS for sensitive environments

3. Worker Security:
   - Apply the same security controls to worker pods as main pods
   - Restrict worker pod network access to only required services
   - Monitor worker logs for security events
   - Ensure secure handling of workflow data during pod termination

4. Queue Security:
   - Implement Redis ACLs to restrict access to specific queues
   - Monitor queue lengths for potential DoS conditions
   - Set appropriate TTL for queue items
   - Implement rate limiting for workflow execution

## Monitoring and Auditing

1. Azure Monitor Integration:
   ```yaml
   apiVersion: apps/v1
   kind: DaemonSet
   metadata:
     name: omsagent
     namespace: n8n
   spec:
     selector:
       matchLabels:
         app: omsagent
     template:
       metadata:
         labels:
           app: omsagent
       spec:
         containers:
         - name: omsagent
           image: mcr.microsoft.com/azuremonitor/containerinsights/ciprod:latest
           env:
           - name: WSID
             value: <workspace-id>
           - name: KEY
             value: <workspace-key>
   ```

2. Audit Logging:
   - Enable Kubernetes audit logging
   - Configure log retention policies
   - Set up alerts for security events
   - Monitor Redis access logs
   - Track pod termination events for abnormal patterns

3. Graceful Shutdown Monitoring:
   - Monitor for failed graceful shutdowns
   - Alert on workflow execution failures during termination
   - Track termination duration metrics
   - Identify potential security issues during pod lifecycle events

## Regular Maintenance

1. Update Schedule:
   - Regular security patches
   - Kubernetes version updates
   - n8n version updates
   - Redis version updates
   - Dependencies updates

2. Security Scanning:
   - Container image scanning
   - Network vulnerability scanning
   - Configuration auditing
   - Redis security benchmarking

## Incident Response

1. Response Plan:
   - Document incident procedures
   - Define escalation paths
   - Maintain contact information
   - Regular drills and updates

2. Recovery Procedures:
   - Backup restoration
   - Service reconstruction
   - Post-incident analysis

## Compliance

1. Documentation:
   - Security policies
   - Access procedures
   - Change management
   - Audit records

2. Regular Reviews:
   - Security assessments
   - Compliance audits
   - Policy updates
   - Training and awareness 