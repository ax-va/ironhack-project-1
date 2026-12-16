#!/usr/bin/env bash
# deploy.sh: deploys the voting app on the three servers. Run it from the root of the repository after terraform apply.
#
# What a good deploy script does:
#   - strict mode (set -euo pipefail)
#   - the addresses come from `terraform output`, never typed by hand
#   - the order is: the data machine first, then the worker, then the web machine
#   - a health check after each tier, and a non-zero exit if anything fails
#   - idempotent: running it twice breaks nothing
#
# The application's code is in this repository (vote/, worker/, result/), and every server must run the same code.
set -Eeuo pipefail

trap 'echo "[ERROR] Deployment failed at line ${LINENO}." >&2' ERR

cd "$(dirname "$0")"

# Project paths
PROJECT_DIR="$(pwd)"
TERRAFORM_DIR="${PROJECT_DIR}/terraform"
SSH_CONFIG="${PROJECT_DIR}/ssh_config"
SSH_KEY="${PROJECT_DIR}/votingapp.pem"
KNOWN_HOSTS="${PROJECT_DIR}/.known_hosts"

# Retrieve server addresses from Terraform
echo "[INFO] Retrieving server addresses..."

WEB_IP="$(terraform -chdir="${TERRAFORM_DIR}" output -raw web_public_ip)"
WEB_PRIVATE_IP="$(terraform -chdir="${TERRAFORM_DIR}" output -raw web_private_ip)"
WORKER_IP="$(terraform -chdir="${TERRAFORM_DIR}" output -raw worker_private_ip)"
DATA_IP="$(terraform -chdir="${TERRAFORM_DIR}" output -raw data_private_ip)"

# Generate SSH configuration
echo "[INFO] Generating SSH configuration..."

cat > "${SSH_CONFIG}" <<EOF
Host votingapp-*
    User ubuntu
    IdentityFile "${SSH_KEY}"
    IdentitiesOnly yes
    UserKnownHostsFile "${KNOWN_HOSTS}"
    StrictHostKeyChecking accept-new
    ServerAliveInterval 30
    ServerAliveCountMax 3
    ConnectTimeout 10
    BatchMode yes

Host votingapp-web
    HostName ${WEB_IP}

Host votingapp-worker
    HostName ${WORKER_IP}
    ProxyJump votingapp-web

Host votingapp-data
    HostName ${DATA_IP}
    ProxyJump votingapp-web
EOF

chmod 600 "${SSH_CONFIG}"

# SSH helper functions
remote() {
    ssh -F "${SSH_CONFIG}" "$@"
}

transfer() {
    scp -F "${SSH_CONFIG}" "$@"
}

# Wait for SSH connectivity
wait_for_ssh() {
    local host="$1"
    local max_attempts=30
    local retry_interval=5

    echo "[INFO] Waiting for SSH on ${host}..."

    for ((attempt=1; attempt<=max_attempts; attempt++)); do
        if remote "${host}" true 2>/dev/null; then
            echo "[SUCCESS] SSH is ready on ${host}."
            return 0
        fi

        echo "[INFO] Attempt ${attempt}/${max_attempts}. Retrying..."
        sleep "${retry_interval}"
    done

    echo "[ERROR] SSH connection failed on ${host}." >&2
    return 1
}

# Wait for cloud-init completion
wait_for_cloud_init() {
    local host="$1"

    echo "[INFO] Waiting for cloud-init on ${host}..."

    remote "${host}" \
        "sudo timeout 300 cloud-init status --wait"

    echo "[SUCCESS] Cloud-init completed on ${host}."
}

# Wait for all servers to become ready
for host in votingapp-web votingapp-data votingapp-worker; do
    wait_for_ssh "${host}"
    wait_for_cloud_init "${host}"
done

echo "[SUCCESS] All servers are ready for deployment."

# Deploy data tier
echo "[INFO] Deploying data tier..."

remote votingapp-data 'sudo bash -s' <<'EOF'
set -euo pipefail

export DEBIAN_FRONTEND=noninteractive

apt-get \
    -o Acquire::Retries=5 \
    -o Acquire::http::Timeout=15 \
    -o Acquire::https::Timeout=15 \
    update --error-on=any

apt-get install -y \
    postgresql \
    postgresql-client \
    redis-server \
    redis-tools
EOF

# Configure PostgreSQL network access
echo "[INFO] Configuring PostgreSQL..."

remote votingapp-data 'sudo bash -s' <<EOF
set -euo pipefail

sudo -u postgres psql -v ON_ERROR_STOP=1 \
    -c "ALTER SYSTEM SET listen_addresses = 'localhost,${DATA_IP}';"
EOF

# Configure Redis network access and persistence
echo "[INFO] Configuring Redis..."

remote votingapp-data 'sudo bash -s' <<EOF
set -euo pipefail

REDIS_CONFIG="/etc/redis/redis.conf"

sed -i -E \
    -e "s/^bind .*/bind 127.0.0.1 ${DATA_IP}/" \
    -e 's/^protected-mode .*/protected-mode no/' \
    -e 's/^appendonly .*/appendonly yes/' \
    -e 's/^appendfsync .*/appendfsync everysec/' \
    "\${REDIS_CONFIG}"
EOF

# Transfer systemd drop-in configurations
echo "[INFO] Deploying data tier systemd configurations..."

transfer \
    "${PROJECT_DIR}/systemd/postgresql@16-main.service.d/override.conf" \
    votingapp-data:/tmp/postgresql-override.conf

transfer \
    "${PROJECT_DIR}/systemd/redis-server.service.d/override.conf" \
    votingapp-data:/tmp/redis-override.conf


remote votingapp-data 'sudo bash -s' <<'EOF'
set -euo pipefail

install -D -m 644 \
    /tmp/postgresql-override.conf \
    /etc/systemd/system/postgresql@16-main.service.d/override.conf

install -D -m 644 \
    /tmp/redis-override.conf \
    /etc/systemd/system/redis-server.service.d/override.conf

rm -f /tmp/postgresql-override.conf \
      /tmp/redis-override.conf

systemctl daemon-reload

systemctl enable postgresql redis-server

systemctl restart postgresql@16-main redis-server
EOF

# Verify data tier services
echo "[INFO] Checking data tier services..."

remote votingapp-data 'sudo bash -s' <<'EOF'
set -euo pipefail

systemctl is-active --quiet postgresql@16-main
systemctl is-active --quiet redis-server

[[ "$(sudo -u postgres psql -At -v ON_ERROR_STOP=1 \
    -c 'SELECT 1;')" == "1" ]]

[[ "$(redis-cli ping)" == "PONG" ]]
EOF

echo "[SUCCESS] PostgreSQL and Redis are running."

# Generate database secrets
echo "[INFO] Preparing database secrets..."

SECRETS_DIR="${PROJECT_DIR}/.secrets"

mkdir -p "${SECRETS_DIR}"
chmod 700 "${SECRETS_DIR}"

generate_secret() {
    local secret_file="$1"

    if [[ ! -s "${secret_file}" ]]; then
        (umask 077; openssl rand -hex 24 > "${secret_file}")
    fi

    chmod 600 "${secret_file}"
}

generate_secret "${SECRETS_DIR}/worker_password"
generate_secret "${SECRETS_DIR}/result_password"

WORKER_DB_PASSWORD="$(cat "${SECRETS_DIR}/worker_password")"
RESULT_DB_PASSWORD="$(cat "${SECRETS_DIR}/result_password")"

# Validate database secrets
if [[ ! "${WORKER_DB_PASSWORD}" =~ ^[0-9a-f]{48}$ ]] ||
   [[ ! "${RESULT_DB_PASSWORD}" =~ ^[0-9a-f]{48}$ ]]; then

    echo "[ERROR] Invalid database secret format." >&2
    exit 1
fi

DB_NAME="votingapp"
WORKER_DB_USER="voting_worker"
RESULT_DB_USER="voting_result"

# Configure PostgreSQL database and roles
echo "[INFO] Configuring database roles..."

remote votingapp-data 'sudo -u postgres psql -v ON_ERROR_STOP=1' <<EOF
SET password_encryption = 'scram-sha-256';

SELECT 'CREATE ROLE ${WORKER_DB_USER} LOGIN'
WHERE NOT EXISTS (
    SELECT 1 FROM pg_roles
    WHERE rolname = '${WORKER_DB_USER}'
)
\gexec

SELECT 'CREATE ROLE ${RESULT_DB_USER} LOGIN'
WHERE NOT EXISTS (
    SELECT 1 FROM pg_roles
    WHERE rolname = '${RESULT_DB_USER}'
)
\gexec

ALTER ROLE ${WORKER_DB_USER}
    PASSWORD '${WORKER_DB_PASSWORD}';

ALTER ROLE ${RESULT_DB_USER}
    PASSWORD '${RESULT_DB_PASSWORD}';

SELECT 'CREATE DATABASE ${DB_NAME} OWNER ${WORKER_DB_USER}'
WHERE NOT EXISTS (
    SELECT 1 FROM pg_database
    WHERE datname = '${DB_NAME}'
)
\gexec

REVOKE CONNECT ON DATABASE ${DB_NAME} FROM PUBLIC;

GRANT CONNECT ON DATABASE ${DB_NAME}
    TO ${WORKER_DB_USER}, ${RESULT_DB_USER};
EOF

# Configure database permissions
echo "[INFO] Configuring database permissions..."

remote votingapp-data \
    "sudo -u postgres psql -d ${DB_NAME} -v ON_ERROR_STOP=1" <<EOF

GRANT USAGE ON SCHEMA public TO ${RESULT_DB_USER};

GRANT SELECT ON ALL TABLES IN SCHEMA public
    TO ${RESULT_DB_USER};

ALTER DEFAULT PRIVILEGES FOR ROLE ${WORKER_DB_USER}
    IN SCHEMA public
    GRANT SELECT ON TABLES TO ${RESULT_DB_USER};
EOF

# Configure PostgreSQL host-based authentication
echo "[INFO] Configuring PostgreSQL authentication..."

remote votingapp-data 'sudo bash -s' <<EOF
set -euo pipefail

PG_HBA="/etc/postgresql/16/main/pg_hba.conf"

# Remove previously managed authentication rules
sed -i '/^# BEGIN VOTINGAPP$/,/^# END VOTINGAPP$/d' "\${PG_HBA}"

# Add application authentication rules
cat >> "\${PG_HBA}" <<HBA
# BEGIN VOTINGAPP
host    ${DB_NAME}    ${WORKER_DB_USER}    ${WORKER_IP}/32         scram-sha-256
host    ${DB_NAME}    ${RESULT_DB_USER}    ${WEB_PRIVATE_IP}/32    scram-sha-256
# END VOTINGAPP
HBA

# Reload PostgreSQL authentication configuration
systemctl reload postgresql@16-main
EOF

echo "[SUCCESS] PostgreSQL authentication configured."

# Install database client utilities
echo "[INFO] Installing database client utilities..."

for host in votingapp-worker votingapp-web; do
    remote "${host}" 'sudo bash -s' <<'EOF'
set -euo pipefail

export DEBIAN_FRONTEND=noninteractive

apt-get \
    -o Acquire::Retries=5 \
    -o Acquire::http::Timeout=15 \
    -o Acquire::https::Timeout=15 \
    update --error-on=any

apt-get install -y postgresql-client redis-tools
EOF
done

# Verify worker database connectivity
echo "[INFO] Checking worker database connectivity..."

remote votingapp-worker 'bash -s' <<EOF
set -euo pipefail

export PGPASSWORD="${WORKER_DB_PASSWORD}"
export PGCONNECT_TIMEOUT=5

[[ "\$(psql \
    -h ${DATA_IP} \
    -U ${WORKER_DB_USER} \
    -d ${DB_NAME} \
    -At \
    -v ON_ERROR_STOP=1 \
    -c 'SELECT 1;')" == "1" ]]

unset PGPASSWORD

[[ "\$(redis-cli -h ${DATA_IP} ping)" == "PONG" ]]
EOF

echo "[SUCCESS] Worker database connectivity verified."

# Verify web database connectivity
echo "[INFO] Checking web database connectivity..."

remote votingapp-web 'bash -s' <<EOF
set -euo pipefail

export PGPASSWORD="${RESULT_DB_PASSWORD}"
export PGCONNECT_TIMEOUT=5

[[ "\$(psql \
    -h ${DATA_IP} \
    -U ${RESULT_DB_USER} \
    -d ${DB_NAME} \
    -At \
    -v ON_ERROR_STOP=1 \
    -c 'SELECT 1;')" == "1" ]]

unset PGPASSWORD

[[ "\$(redis-cli -h ${DATA_IP} ping)" == "PONG" ]]
EOF

echo "[SUCCESS] Web database connectivity verified."
echo "[SUCCESS] Data tier deployment completed."

# Deploy worker tier
echo "[INFO] Deploying worker tier..."

# Install .NET SDK
echo "[INFO] Installing .NET SDK..."

remote votingapp-worker 'sudo bash -s' <<'EOF'
set -euo pipefail

export DEBIAN_FRONTEND=noninteractive

apt-get install -y dotnet-sdk-10.0
EOF

# Create worker service account
echo "[INFO] Preparing worker service account..."

remote votingapp-worker 'sudo bash -s' <<'EOF'
set -euo pipefail

if ! id voting-worker &>/dev/null; then
    useradd \
        --system \
        --user-group \
        --home-dir /opt/votingapp/worker \
        --no-create-home \
        --shell /usr/sbin/nologin \
        voting-worker
fi

install -d \
    -o root \
    -g voting-worker \
    -m 750 \
    /opt/votingapp/worker
EOF

# Transfer worker application code
echo "[INFO] Transferring worker application code..."

remote votingapp-worker \
    'rm -rf /home/ubuntu/worker'

transfer -r \
    "${PROJECT_DIR}/worker" \
    votingapp-worker:/home/ubuntu/

# Build and publish worker
echo "[INFO] Building worker application..."

remote votingapp-worker 'bash -s' <<'EOF'
set -euo pipefail

dotnet restore /home/ubuntu/worker/Worker.csproj

dotnet publish \
    /home/ubuntu/worker/Worker.csproj \
    -c Release \
    -o /home/ubuntu/worker-publish \
    --no-restore
EOF

# Install worker application
echo "[INFO] Installing worker application..."

remote votingapp-worker 'sudo bash -s' <<'EOF'
set -euo pipefail

# Stop the existing service before updating the application
if systemctl is-active --quiet worker.service; then
    systemctl stop worker.service
fi

# Remove previous build artifacts
find /opt/votingapp/worker -mindepth 1 -delete

# Install new build artifacts
cp -a /home/ubuntu/worker-publish/. /opt/votingapp/worker/

chown -R root:voting-worker /opt/votingapp/worker
chmod -R u=rwX,g=rX,o= /opt/votingapp/worker
EOF

# Configure worker environment
echo "[INFO] Configuring worker environment..."

remote votingapp-worker 'sudo bash -s' <<EOF
set -euo pipefail

install -d -o root -g root -m 750 /etc/votingapp

umask 077

cat > /etc/votingapp/worker.env <<ENV
DB_HOST=${DATA_IP}
DB_USERNAME=${WORKER_DB_USER}
DB_PASSWORD=${WORKER_DB_PASSWORD}
DB_NAME=${DB_NAME}
REDIS_HOST=${DATA_IP}
VOTING_MODE=every-click
ENV

chown root:root /etc/votingapp/worker.env
chmod 600 /etc/votingapp/worker.env
EOF

# Deploy worker systemd service
echo "[INFO] Deploying worker systemd service..."

transfer \
    "${PROJECT_DIR}/systemd/worker.service" \
    votingapp-worker:/tmp/worker.service

remote votingapp-worker 'sudo bash -s' <<'EOF'
set -euo pipefail

install -o root -g root -m 644 \
    /tmp/worker.service \
    /etc/systemd/system/worker.service

rm -f /tmp/worker.service

systemctl daemon-reload
systemctl enable worker.service
systemctl restart worker.service
EOF

echo "[SUCCESS] Worker service started."

# Verify worker service
echo "[INFO] Checking worker health..."

remote votingapp-worker \
    'systemctl is-active --quiet worker.service'

# Wait for worker database initialization
remote votingapp-web 'bash -s' <<EOF
set -euo pipefail

export PGPASSWORD="${RESULT_DB_PASSWORD}"
export PGCONNECT_TIMEOUT=5

for ((attempt=1; attempt<=30; attempt++)); do
    if psql \
        -h ${DATA_IP} \
        -U ${RESULT_DB_USER} \
        -d ${DB_NAME} \
        -At \
        -v ON_ERROR_STOP=1 \
        -c 'SELECT COUNT(*) FROM public.votes;' \
        >/dev/null 2>&1; then

        echo "[SUCCESS] Worker database initialization verified."
        exit 0
    fi

    sleep 2
done

echo "[ERROR] Worker database initialization check failed." >&2
exit 1
EOF

remote votingapp-worker \
    'systemctl is-active --quiet worker.service'

echo "[SUCCESS] Worker tier deployment completed."

# Deploy web tier
echo "[INFO] Deploying web tier..."

# Install Python dependencies
echo "[INFO] Installing Python dependencies..."

remote votingapp-web 'sudo bash -s' <<'EOF'
set -euo pipefail

export DEBIAN_FRONTEND=noninteractive

REPO_HOST="security.ubuntu.com"

# Remove temporary repository mapping
cleanup_hosts() {
    sed -i '/# VOTINGAPP_APT$/d' /etc/hosts
}

trap cleanup_hosts EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# Remove any leftover temporary mapping
cleanup_hosts

# Resolve available repository backends
mapfile -t REPO_IPS < <(
    getent ahostsv4 "${REPO_HOST}" |
        awk '{print $1}' |
        sort -u
)

if ((${#REPO_IPS[@]} == 0)); then
    echo "[ERROR] No repository backends found." >&2
    exit 1
fi

# Try each repository backend
for ip in "${REPO_IPS[@]}"; do
    echo "[INFO] Trying repository backend ${ip}..."

    cleanup_hosts

    printf '\n%s %s # VOTINGAPP_APT\n' \
        "${ip}" "${REPO_HOST}" >> /etc/hosts

    if apt-get \
        -o Acquire::ForceIPv4=true \
        -o Acquire::Retries=1 \
        -o Acquire::http::Timeout=15 \
        -o Acquire::https::Timeout=15 \
        update --error-on=any &&
       apt-get \
        -o Acquire::ForceIPv4=true \
        -o Acquire::Retries=1 \
        -o Acquire::http::Timeout=15 \
        -o Acquire::https::Timeout=15 \
        install -y \
            python3 \
            python3-venv \
            python3-pip; then

        echo "[SUCCESS] Python dependencies installed."
        exit 0
    fi

    echo "[WARNING] APT failed using ${ip}."
done

echo "[ERROR] All repository backends failed." >&2
exit 1
EOF

# Install Node.js 24 LTS
echo "[INFO] Installing Node.js 24 LTS..."

remote votingapp-web 'sudo bash -s' <<'EOF'
set -euo pipefail

export DEBIAN_FRONTEND=noninteractive

if ! command -v node >/dev/null 2>&1 ||
   [[ "$(node --version)" != v24.* ]]; then

    SETUP_SCRIPT="$(mktemp)"

    trap 'rm -f "${SETUP_SCRIPT}"' EXIT

    curl -fsSL \
        https://deb.nodesource.com/setup_24.x \
        -o "${SETUP_SCRIPT}"

    bash "${SETUP_SCRIPT}"

    apt-get install -y nodejs
fi
EOF

# Create web service accounts
echo "[INFO] Preparing web service accounts..."

remote votingapp-web 'sudo bash -s' <<'EOF'
set -euo pipefail

if ! id voting-vote &>/dev/null; then
    useradd \
        --system \
        --user-group \
        --home-dir /var/lib/voting-vote \
        --create-home \
        --shell /usr/sbin/nologin \
        voting-vote
fi

if ! id voting-result &>/dev/null; then
    useradd \
        --system \
        --user-group \
        --home-dir /opt/votingapp/result \
        --no-create-home \
        --shell /usr/sbin/nologin \
        voting-result
fi

install -d \
    -o root \
    -g voting-vote \
    -m 750 \
    /opt/votingapp/vote

install -d \
    -o root \
    -g voting-result \
    -m 750 \
    /opt/votingapp/result
EOF

# Transfer vote application code
echo "[INFO] Transferring vote application code..."

remote votingapp-web \
    'rm -rf /home/ubuntu/vote'

transfer -r \
    "${PROJECT_DIR}/vote" \
    votingapp-web:/home/ubuntu/


# Install vote application
echo "[INFO] Installing vote application..."

remote votingapp-web 'sudo bash -s' <<'EOF'
set -euo pipefail

# Stop the existing service before updating the application
if systemctl is-active --quiet vote.service; then
    systemctl stop vote.service
fi

# Remove previous application files
find /opt/votingapp/vote -mindepth 1 -delete

# Install application files
cp -a /home/ubuntu/vote/. /opt/votingapp/vote/

# Create Python virtual environment
python3 -m venv /opt/votingapp/vote/.venv

# Upgrade pip
/opt/votingapp/vote/.venv/bin/python -m pip install --upgrade pip

# Install Python dependencies
/opt/votingapp/vote/.venv/bin/python -m pip install \
    -r /opt/votingapp/vote/requirements.txt

# Configure application ownership and permissions
chown -R root:voting-vote /opt/votingapp/vote
chmod -R u=rwX,g=rX,o= /opt/votingapp/vote
EOF

# Configure vote environment
echo "[INFO] Configuring vote environment..."

remote votingapp-web 'sudo bash -s' <<EOF
set -euo pipefail

install -d -o root -g root -m 750 /etc/votingapp

umask 077

cat > /etc/votingapp/vote.env <<ENV
REDIS_HOST=${DATA_IP}
REDIS_PORT=6379
OPTION_A=Cats
OPTION_B=Dogs
VOTING_MODE=every-click
ENV

chown root:root /etc/votingapp/vote.env
chmod 600 /etc/votingapp/vote.env
EOF

# Deploy vote systemd service
echo "[INFO] Deploying vote systemd service..."

transfer \
    "${PROJECT_DIR}/systemd/vote.service" \
    votingapp-web:/tmp/vote.service

remote votingapp-web 'sudo bash -s' <<'EOF'
set -euo pipefail

install -o root -g root -m 644 \
    /tmp/vote.service \
    /etc/systemd/system/vote.service

rm -f /tmp/vote.service

systemctl daemon-reload
systemctl enable vote.service
systemctl restart vote.service
EOF

echo "[SUCCESS] Vote service started."


# Verify vote application health
echo "[INFO] Checking vote application health..."

remote votingapp-web 'bash -s' <<'EOF'
set -euo pipefail

for ((attempt=1; attempt<=30; attempt++)); do
    if systemctl is-active --quiet vote.service &&
       curl -fsS --max-time 5 \
           http://127.0.0.1:80/ >/dev/null 2>&1; then

        echo "[SUCCESS] Vote application is healthy."
        exit 0
    fi

    sleep 2
done

echo "[ERROR] Vote application health check failed." >&2
exit 1
EOF

# Transfer result application code
echo "[INFO] Transferring result application code..."

remote votingapp-web \
    'rm -rf /home/ubuntu/result'

transfer -r \
    "${PROJECT_DIR}/result" \
    votingapp-web:/home/ubuntu/

# Install result application
echo "[INFO] Installing result application..."

remote votingapp-web 'sudo bash -s' <<'EOF'
set -euo pipefail

# Stop the existing service before updating the application
if systemctl is-active --quiet result.service; then
    systemctl stop result.service
fi

# Remove previous application files
find /opt/votingapp/result -mindepth 1 -delete

# Install application files
cp -a /home/ubuntu/result/. /opt/votingapp/result/

# Install Node.js dependencies
npm --prefix /opt/votingapp/result ci --omit=dev

# Configure application ownership and permissions
chown -R root:voting-result /opt/votingapp/result
chmod -R u=rwX,g=rX,o= /opt/votingapp/result
EOF

# Configure result environment
echo "[INFO] Configuring result environment..."

remote votingapp-web 'sudo bash -s' <<EOF
set -euo pipefail

install -d -o root -g root -m 750 /etc/votingapp

umask 077

cat > /etc/votingapp/result.env <<ENV
PORT=8080
PG_HOST=${DATA_IP}
PG_PORT=5432
PG_USER=${RESULT_DB_USER}
PG_PASSWORD=${RESULT_DB_PASSWORD}
PG_DATABASE=${DB_NAME}
ENV

chown root:root /etc/votingapp/result.env
chmod 600 /etc/votingapp/result.env
EOF

# Deploy result systemd service
echo "[INFO] Deploying result systemd service..."

transfer \
    "${PROJECT_DIR}/systemd/result.service" \
    votingapp-web:/tmp/result.service

remote votingapp-web 'sudo bash -s' <<'EOF'
set -euo pipefail

install -o root -g root -m 644 \
    /tmp/result.service \
    /etc/systemd/system/result.service

rm -f /tmp/result.service

systemctl daemon-reload
systemctl enable result.service
systemctl restart result.service
EOF

echo "[SUCCESS] Result service started."

# Verify result application health
echo "[INFO] Checking result application health..."

remote votingapp-web 'bash -s' <<'EOF'
set -euo pipefail

for ((attempt=1; attempt<=30; attempt++)); do
    if systemctl is-active --quiet result.service &&
       curl -fsS --max-time 5 \
           http://127.0.0.1:8080/ >/dev/null 2>&1; then

        echo "[SUCCESS] Result application is healthy."
        exit 0
    fi

    sleep 2
done

echo "[ERROR] Result application health check failed." >&2
exit 1
EOF

echo "[SUCCESS] Web tier deployment completed."

# Verify public application endpoints
echo "[INFO] Checking public application endpoints..."

curl -fsS --max-time 10 \
    "http://${WEB_IP}:80/" >/dev/null

echo "[SUCCESS] Public vote endpoint is reachable."

curl -fsS --max-time 10 \
    "http://${WEB_IP}:8080/" >/dev/null

echo "[SUCCESS] Public result endpoint is reachable."

# Display deployment summary
echo
echo "[SUCCESS] Voting application deployment completed."
echo
echo "Vote URL:   http://${WEB_IP}:80/"
echo "Result URL: http://${WEB_IP}:8080/"
echo