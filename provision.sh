#!/usr/bin/env bash

set -euo pipefail
cd "$(dirname "$0")"

# Project paths
PROJECT_DIR="$(pwd)"
TERRAFORM_DIR="${PROJECT_DIR}/terraform"

# Initialize Terraform
terraform -chdir="${TERRAFORM_DIR}" init \
    -backend-config=backend.tfbackend \
    -input=false

# Detect current public IP address
echo "[INFO] Detecting public IP address..."

PUBLIC_IP="$(curl -fsS https://checkip.amazonaws.com)"
ADMIN_CIDR="${PUBLIC_IP}/32"

echo "[INFO] Admin CIDR: ${ADMIN_CIDR}"

# Generate Terraform variables file
echo "[INFO] Generating terraform.tfvars..."

cat > "${TERRAFORM_DIR}/terraform.tfvars" <<EOF
admin_cidr = "${ADMIN_CIDR}"
EOF


# Create and apply Terraform execution plan
echo "[INFO] Creating and applying Terraform plan..."

terraform -chdir="${TERRAFORM_DIR}" apply

echo "[SUCCESS] Infrastructure provisioning completed."