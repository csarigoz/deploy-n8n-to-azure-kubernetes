#!/bin/bash

# Script to generate secrets for n8n deployment
set -e

# Create output directory
mkdir -p ../kubernetes/secrets/generated

# Generate random passwords
POSTGRES_USER="postgres"
POSTGRES_PASSWORD=$(openssl rand -base64 20)
POSTGRES_NON_ROOT_USER="n8n"
POSTGRES_NON_ROOT_PASSWORD=$(openssl rand -base64 20)
N8N_ENCRYPTION_KEY=$(openssl rand -base64 32)

# Create postgres-secret.yaml
cat > ../kubernetes/secrets/generated/postgres-secret.yaml << EOF
apiVersion: v1
kind: Secret
metadata:
  name: postgres-secret
  namespace: n8n
type: Opaque
data:
  POSTGRES_USER: $(echo -n "$POSTGRES_USER" | base64)
  POSTGRES_PASSWORD: $(echo -n "$POSTGRES_PASSWORD" | base64)
  POSTGRES_NON_ROOT_USER: $(echo -n "$POSTGRES_NON_ROOT_USER" | base64)
  POSTGRES_NON_ROOT_PASSWORD: $(echo -n "$POSTGRES_NON_ROOT_PASSWORD" | base64)
EOF

# Create n8n-secret.yaml
cat > ../kubernetes/secrets/generated/n8n-secret.yaml << EOF
apiVersion: v1
kind: Secret
metadata:
  name: n8n-secret
  namespace: n8n
type: Opaque
data:
  N8N_ENCRYPTION_KEY: $(echo -n "$N8N_ENCRYPTION_KEY" | base64)
EOF

echo "Secrets generated successfully in ../kubernetes/secrets/generated/"
echo "IMPORTANT: Keep these values secure. They are required for database access and encryption."
echo "PostgreSQL Root User: $POSTGRES_USER"
echo "PostgreSQL Root Password: $POSTGRES_PASSWORD"
echo "PostgreSQL n8n User: $POSTGRES_NON_ROOT_USER"
echo "PostgreSQL n8n Password: $POSTGRES_NON_ROOT_PASSWORD"
echo "n8n Encryption Key: $N8N_ENCRYPTION_KEY" 