# AWS Voting Application - Infrastructure & Deployment

**Ironhack DevOps Engineering & Cloud Computing Bootcamp - Project 1**

## 1. Project Overview

This project demonstrates automated provisioning, configuration, deployment, and lifecycle management of a distributed voting application on AWS.

Five services run natively on three Linux EC2 instances under systemd, without Docker, containers, or Ansible. The original application source code remains unchanged; configuration is supplied externally through environment variables.

### Project Objectives

- Provision reproducible infrastructure using Terraform.
- Implement public and private network segmentation and Security Groups.
- Automate deployment using Bash and manage services using systemd.
- Protect credentials and Terraform state.
- Support repeatable deployment and infrastructure teardown.

## 2. Architecture

![AWS Voting Application Architecture](architecture.png)

The web tier hosts Vote and Result, the worker tier processes votes, and the data tier hosts Redis and PostgreSQL. Only the web instance has a public IP address. Private instances are accessed through the web server using SSH ProxyJump and use a NAT Gateway for outbound internet connectivity. The infrastructure occupies a single Availability Zone.

## 3. Technology Stack

| Component                  | Technology                         |
| -------------------------- | ---------------------------------- |
| Cloud                      | AWS                                |
| Infrastructure as Code     | Terraform                          |
| Operating system           | Ubuntu Server 24.04 LTS            |
| Deployment                 | Bash                               |
| Service management         | systemd                            |
| Vote                       | Python, Flask, Gunicorn            |
| Worker                     | .NET 10                            |
| Result                     | Node.js 24 LTS, Express, Socket.IO |
| Message queue              | Redis                              |
| Database                   | PostgreSQL 16                      |
| Remote state               | Amazon S3                          |
| Administration             | OpenSSH, ProxyJump                 |
| Version control            | Git, GitHub                        |
| Architecture documentation | Mermaid                            |

## 4. AWS Infrastructure

### Network Configuration

| Resource              | Configuration                          |
| --------------------- | -------------------------------------- |
| Region                | us-east-1                              |
| VPC                   | 10.40.0.0/16                           |
| Public subnet         | 10.40.1.0/24                           |
| Private worker subnet | 10.40.11.0/24                          |
| Private data subnet   | 10.40.21.0/24                          |
| Internet Gateway      | Public internet connectivity           |
| NAT Gateway           | Private instance outbound connectivity |
| Public route table    | Default route through Internet Gateway |
| Private route table   | Default route through NAT Gateway      |

### EC2 Instances

| Server        | Instance type | vCPU |   RAM | Services                    |
| ------------- | ------------- | ---: | ----: | --------------------------- |
| web-server    | t3.small      |    2 | 2 GiB | Vote, Result, SSH jump host |
| worker-server | t3.medium     |    2 | 4 GiB | Worker                      |
| data-server   | t3.micro      |    2 | 1 GiB | Redis, PostgreSQL           |

The web server accommodates two application services. The worker has additional memory for the .NET SDK, compilation, and runtime. The data server is sized for the limited educational workload.

All instances use Ubuntu 24.04 LTS, encrypted 20 GiB gp3 root volumes, enforced IMDSv2, a Terraform-managed ED25519 SSH key pair, and project and student resource tags.

## 5. Application Data Flow

1. A user opens Vote on TCP port 80.
2. Vote pushes a vote into Redis using RPUSH.
3. Worker retrieves the vote using LPOP.
4. Worker processes the vote and writes it to PostgreSQL.
5. Result periodically queries PostgreSQL.
6. Updated results reach browsers through Socket.IO on TCP port 8080.

Internal application connections use private addresses and do not traverse the NAT Gateway.

## 6. Security

### Security Groups

| Destination | Protocol / Port | Allowed source              |
| ----------- | --------------- | --------------------------- |
| Web         | TCP 22          | Administrator public IP /32 |
| Web         | TCP 80          | 0.0.0.0/0                   |
| Web         | TCP 8080        | 0.0.0.0/0                   |
| Worker      | TCP 22          | Web Security Group          |
| Data        | TCP 22          | Web Security Group          |
| Data        | TCP 6379        | Web Security Group          |
| Data        | TCP 6379        | Worker Security Group       |
| Data        | TCP 5432        | Web Security Group          |
| Data        | TCP 5432        | Worker Security Group       |

All three Security Groups permit outbound IPv4 traffic. Security Groups are stateful, so response traffic for permitted connections is automatically allowed.

### Host and Application Security

- Worker and data instances have no public IP addresses.
- PostgreSQL and Redis listen on localhost and the data server's private address.
- PostgreSQL uses SCRAM-SHA-256 authentication for application connections, restricted through `pg_hba.conf`.
- Separate database roles are used for Worker and Result; Result has read-only access to application tables.
- Database passwords are generated using OpenSSL.
- Application credentials are stored in root-owned environment files with permissions `0600`.
- All five services run under non-root service accounts.
- Vote uses `CAP_NET_BIND_SERVICE` to bind to port 80 without running as root.
- SSH private keys, credentials, and Terraform state files are excluded from Git.

### Service Discovery

Private IP addresses are obtained dynamically from Terraform outputs during deployment. Application connection settings are stored in systemd environment files under `/etc/votingapp/`. No application source code changes or manually entered infrastructure IP addresses are required.

## 7. Repository Structure

```text
.
├── .lab/
│   └── handle.sh
├── docs/
│   ├── README.md
│   ├── architecture.mmd
│   └── architecture.png
│   └── presentation.md
├── terraform/
│   ├── providers.tf
│   ├── variables.tf
│   ├── network.tf
│   ├── security.tf
│   ├── keypair.tf
│   ├── servers.tf
│   └── outputs.tf
├── systemd/
│   ├── vote.service
│   ├── worker.service
│   ├── result.service
│   ├── postgresql@16-main.service.d/
│   │   └── override.conf
│   └── redis-server.service.d/
│       └── override.conf
├── vote/
├── worker/
├── result/
├── provision.sh
├── deploy.sh
├── teardown.sh
├── verify-teardown.sh
├── notes.md
└── README.md
```

PostgreSQL and Redis use distribution-provided systemd units with custom drop-in configuration files. The tree shows the main project files, not every repository file.

## 8. Prerequisites

- Linux workstation with AWS CLI v2 and configured AWS credentials.
- Terraform 1.10 or newer.
- Git, Bash, OpenSSH client, curl, OpenSSL, and Python 3.
- AWS permissions to manage the required EC2, VPC, and S3 resources.

Clone the repository if it is not already present:

```bash
mkdir -p ~/Projects
git clone https://github.com/ax-va/ironhack-project-1.git \
    ~/Projects/ironhack-project-1
```

Set the project directory and region in the current shell:

```bash
export PROJECT_DIR="$HOME/Projects/ironhack-project-1"
export AWS_DEFAULT_REGION="us-east-1"
```

Verify the AWS identity:

```bash
aws sts get-caller-identity --no-cli-pager
```

## 9. Terraform Remote State

The dedicated S3 backend uses versioning, AES256 server-side encryption, Block Public Access, native S3 locking (`use_lockfile`), and project-specific tags. The bucket is created separately because it must exist before Terraform initialization.

### Determine the Bucket Name

```bash
STUDENT="$(bash "${PROJECT_DIR}/.lab/handle.sh")"
ACCOUNT_ID="$(aws sts get-caller-identity \
    --query Account --output text --no-cli-pager)"
STATE_BUCKET="votingapp-tfstate-${STUDENT}-${ACCOUNT_ID}"
```

### Create the State Bucket

Run the following creation and configuration commands only before the first deployment or after the bucket has been completely removed. If the project's correctly configured bucket already exists, reuse it and proceed to backend configuration.

```bash
aws s3api create-bucket \
    --bucket "${STATE_BUCKET}" \
    --region "${AWS_DEFAULT_REGION}" \
    --no-cli-pager

aws s3api put-bucket-versioning \
    --bucket "${STATE_BUCKET}" \
    --versioning-configuration Status=Enabled \
    --no-cli-pager

aws s3api put-bucket-encryption \
    --bucket "${STATE_BUCKET}" \
    --server-side-encryption-configuration \
    '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}' \
    --no-cli-pager

aws s3api put-public-access-block \
    --bucket "${STATE_BUCKET}" \
    --public-access-block-configuration \
    BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true \
    --no-cli-pager

aws s3api put-bucket-tagging \
    --bucket "${STATE_BUCKET}" \
    --tagging "TagSet=[{Key=Project,Value=votingapp},{Key=student,Value=${STUDENT}}]" \
    --no-cli-pager
```

These bucket creation instructions are specific to us-east-1.

### Configure the Terraform Backend

```bash
cat > "${PROJECT_DIR}/terraform/backend.tfbackend" <<BACKEND
bucket = "${STATE_BUCKET}"
key    = "terraform.tfstate"
region = "${AWS_DEFAULT_REGION}"
BACKEND
```

The backend configuration file is excluded from Git. Terraform state contains sensitive information, including generated SSH key material. Access to the bucket and all object versions must be restricted to authorized identities. Encryption and public access blocking do not by themselves restrict other authorized IAM principals in a shared account.

## 10. Provisioning

```bash
"${PROJECT_DIR}/provision.sh"
```

The script initializes Terraform, detects the administrator's public IP, generates the administrator CIDR configuration, and runs Terraform apply. Review the plan and enter `yes` when prompted.

Display the outputs:

```bash
terraform -chdir="${PROJECT_DIR}/terraform" output
```

Outputs include `web_public_ip`, `web_private_ip`, `worker_private_ip`, `data_private_ip`, `vote_url`, and `result_url`.

## 11. Application Deployment

```bash
"${PROJECT_DIR}/deploy.sh"
```

### Data Tier

- Install PostgreSQL and Redis.
- Configure private network bindings and Redis AOF persistence.
- Generate credentials, create the database and roles, and configure client authentication.
- Install systemd drop-ins and verify database and Redis connectivity.

### Worker Tier

- Install the .NET 10 SDK and create a dedicated service account.
- Restore and publish the Worker application.
- Configure environment variables, install and start the systemd service.
- Verify service health and database table availability.

### Web Tier

- Install Python and Node.js dependencies and create dedicated service accounts.
- Configure the Python virtual environment and install application dependencies.
- Configure environment variables and start Vote and Result under systemd.
- Verify local and public HTTP endpoints.

The script uses strict Bash error handling, SSH connection retries, cloud-init readiness checks, and tier-specific health checks. It is designed to be idempotent. Existing credentials and voting data are preserved during repeated deployments against the same infrastructure when the local secrets directory is retained.

## 12. Accessing the Application

```bash
terraform -chdir="${PROJECT_DIR}/terraform" output -raw vote_url
terraform -chdir="${PROJECT_DIR}/terraform" output -raw result_url
```

Open both URLs in a browser. Vote uses HTTP port 80 and Result uses HTTP port 8080. Cast votes and observe the updated results.

## 13. SSH Access

The deployment script generates an SSH configuration using Terraform outputs.

```bash
ssh -F "${PROJECT_DIR}/ssh_config" votingapp-web
ssh -F "${PROJECT_DIR}/ssh_config" votingapp-worker
ssh -F "${PROJECT_DIR}/ssh_config" votingapp-data
```

Private instances are reached through the web server using ProxyJump. The private key remains on the local workstation and does not need to be copied to the jump host. If the administrator's public IP changes, rerun `provision.sh` to update the SSH Security Group rule.

## 14. Service Management and Verification

All five services are managed by systemd and configured to restart on failure.

### Web Server

```bash
ssh -F "${PROJECT_DIR}/ssh_config" votingapp-web \
    'systemctl is-active vote result'
```

### Worker Server

```bash
ssh -F "${PROJECT_DIR}/ssh_config" votingapp-worker \
    'systemctl is-active worker'
```

### Data Server

```bash
ssh -F "${PROJECT_DIR}/ssh_config" votingapp-data \
    'systemctl is-active postgresql@16-main redis-server'
```

### Worker Logs

```bash
ssh -F "${PROJECT_DIR}/ssh_config" votingapp-worker \
    'sudo journalctl -u worker -n 50 --no-pager'
```

### Completed Validation

The following scenarios were successfully tested during project development:

- Infrastructure provisioning and SSH access through the jump host.
- End-to-end vote processing.
- Service recovery and voting data persistence after server reboots.
- Repeated deployment with voting data persistence.
- Infrastructure destruction and clean rebuilding.
- End-to-end application functionality after rebuilding.

A final rebuild using only this documentation remains to be performed.

## 15. Troubleshooting

### SSH Connection Timeout

Verify that the current public IP matches the configured SSH CIDR. Rerun the provisioning script if the address has changed. Do not open SSH to the entire internet.

### Package Installation Failures

During development, Ubuntu package installation intermittently failed because different repository backends returned inconsistent package availability. The Python dependency installation workaround dynamically resolves repository IPv4 addresses, tries individual backends, refreshes package indexes, applies timeouts and retry limits, and removes temporary `/etc/hosts` mappings on normal exit or handled termination. Leftover marked mappings are removed on the next run. No repository IP addresses or package versions are hardcoded, and package signature verification remains enabled. Avoid concurrent deployments because the workaround temporarily changes system-wide hostname resolution.

### Database Connection Failures

Check service status, private network bindings, Security Group rules, PostgreSQL authentication rules, application environment settings, and service logs. Do not expose credentials in logs or screenshots.

Additional development observations are documented in [notes.md](../notes.md).

## 16. Cost Management

Primary costs include EC2 instances, EBS root volumes, NAT Gateway hourly charges and data processing, public IPv4 addresses, and S3 state storage and requests. The infrastructure is intended for temporary educational use. Daily teardown minimizes ongoing charges; the state bucket is retained between development sessions.

## 17. Infrastructure Teardown

### Daily Teardown

```bash
"${PROJECT_DIR}/teardown.sh"
```

Review the destruction plan and enter `yes`. The script destroys Terraform-managed infrastructure and removes generated local deployment files and credentials.

The S3 state bucket is intentionally retained during development. The resource-tag verification check can therefore report the retained bucket and prevent a complete 10/10 verification result.

### Final Teardown

After the final presentation:

1. Run `teardown.sh` and confirm that Terraform destruction completed successfully before deleting state. The retained bucket may cause the verification step to report a failure.
2. Open the Amazon S3 console and locate the dedicated project state bucket.
3. Empty the bucket, including all object versions and delete markers.
4. Delete the empty bucket.
5. Remove any remaining local SSH keys and credentials belonging to the project.
6. Run the final verification script.

```bash
"${PROJECT_DIR}/verify-teardown.sh"
```

Expected final result:

```text
TEARDOWN VERIFIED
```

Only resources belonging to this project and student handle must be removed from the shared AWS account.

## 18. Limitations and Future Improvements

This architecture is designed for an educational workload rather than production use.

Current limitations:

- Single Availability Zone and single instances for each tier.
- No load balancing or automatic scaling.
- Public HTTP endpoints without TLS.
- Redis without application-level authentication.
- Broad outbound Security Group rules and no separately configured host firewall.
- No centralized monitoring or alerting.
- No managed database backups or automated failover.
- Potential vote loss if Worker fails after removing a vote from Redis but before committing it to PostgreSQL.

Potential improvements:

- Multi-AZ infrastructure, Application Load Balancer with HTTPS, and Auto Scaling Groups.
- Amazon RDS and ElastiCache.
- AWS Secrets Manager and dedicated IAM policies for Terraform state access.
- Route 53 private hosted zones for service discovery.
- AWS Systems Manager Session Manager instead of a public SSH jump host.
- Centralized logging and monitoring with Amazon CloudWatch.
- More restrictive outbound network policies.
- Improved message delivery guarantees.

## 19. Credits

This project is based on the Example Voting App, adapted for the Ironhack DevOps and Cloud Engineering Bootcamp.

- [Ironhack Project Starter Repository](https://github.com/professordiogodev/ironhack-project-1)
- [Docker Example Voting App](https://github.com/dockersamples/example-voting-app)

Infrastructure provisioning, deployment automation, systemd configuration, security configuration, and documentation were implemented as part of this project.

## 20. License

See the [LICENSE](../LICENSE) file for licensing information.
