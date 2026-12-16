#!/usr/bin/env bash

set -euo pipefail
cd "$(dirname "$0")"

# Project paths
PROJECT_DIR="$(pwd)"
TERRAFORM_DIR="${PROJECT_DIR}/terraform"

# Destroy infrastructure
echo "[INFO] Destroying infrastructure..."

terraform -chdir="${TERRAFORM_DIR}" destroy

# Clean up local files
echo "[INFO] Cleaning up local files..."

rm -f "${TERRAFORM_DIR}/tfplan" \
      "${PROJECT_DIR}/ssh_config" \
      "${PROJECT_DIR}/.known_hosts"

# Verify teardown
echo "[INFO] Verifying teardown..."

"${PROJECT_DIR}/verify-teardown.sh"