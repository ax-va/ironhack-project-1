# Day 1

## Phase 0

### Project development environment

```console
$ aws sts get-caller-identity
{
    "UserId": "AIDAZ7YT7AEFCMR5PHS2F",
    "Account": "686699774218",
    "Arn": "arn:aws:iam::686699774218:user/dev-delorian"
}
```

```console
$ .lab/handle.sh
dev-delorian
```

```console
$ export AWS_DEFAULT_REGION=us-east-1
```

My Public IPv4 Address
```console
$ curl -s https://checkip.amazonaws.com
176.2.15.31
```

```console
$ terraform version
Terraform v1.17.3
on linux_amd64
```

Add to `.gitignore`
```
# Generated SSH configuration
/ssh_config

# Local Terraform backend configuration
*.tfbackend

# Terraform saved execution plans
*.tfplan
tfplan

# Terraform crash logs
crash.*.log
```

Commit Types

| Type     | Meaning                                         |
| -------- | ----------------------------------------------- |
| feat     | Introduce new functionality                     |
| fix      | Fix a bug                                       |
| docs     | Update documentation                            |
| refactor | Restructure code without changing functionality |
| chore    | Perform maintenance or housekeeping tasks       |
| test     | Add or update tests                             |
| style    | Change code formatting without changing logic   |
| perf     | Improve performance                             |
| ci       | Change CI/CD configuration                      |
| build    | Change build system or dependencies             |

## Phase 1

### Network Parameters

| Resource            | Value           |
| ------------------- | --------------- |
| Region              | `us-east-1`     |
| VPC CIDR            | `10.40.0.0/16`  |
| Public Subnet       | `10.40.1.0/24`  |
| Worker Subnet       | `10.40.11.0/24` |
| Data Subnet         | `10.40.21.0/24` |
| Availability Zones  | 1               |
| Internet Gateway    | 1               |
| NAT Gateway         | 1               |
| Elastic IP          | 1               |
| Custom Route Tables | 2               |
| Security Groups     | 3               |

### EC2 Instance Types

| Parameter     | Web        | Worker      | Data       |
| ------------- | ---------- | ----------- | ---------- |
| Instance Type | `t3.small` | `t3.medium` | `t3.micro` |
| vCPU          | 2          | 2           | 2          |
| RAM           | 2 GiB      | 4 GiB       | 1 GiB      |
| Root EBS      | 20 GiB     | 20 GiB      | 20 GiB     |
| Volume Type   | gp3        | gp3         | gp3        |
| Public IP     | Yes        | No          | No         |
| IMDSv2        | Required   | Required    | Required   |

gp3 = General Purpose SSD, Generation 3

### Security Group Inbound Rules

| Destination | TCP Port | Service       | Source           |
| ----------- | -------- | ------------- | ---------------- |
| Web         | 22       | SSH           | `176.2.15.31/32` |
| Web         | 80       | HTTP (Vote)   | `0.0.0.0/0`      |
| Web         | 8080     | HTTP (Result) | `0.0.0.0/0`      |
| Worker      | 22       | SSH           | Web SG           |
| Data        | 22       | SSH           | Web SG           |
| Data        | 6379     | Redis         | Web SG           |
| Data        | 6379     | Redis         | Worker SG        |
| Data        | 5432     | PostgreSQL    | Web SG           |
| Data        | 5432     | PostgreSQL    | Worker SG        |

### Public Route Table

| Destination    | Target           |
| -------------- | ---------------- |
| `10.40.0.0/16` | local            |
| `0.0.0.0/0`    | Internet Gateway |

### Private Route Table

| Destination    | Target      |
| -------------- | ----------- |
| `10.40.0.0/16` | local       |
| `0.0.0.0/0`    | NAT Gateway |

## Phase 2: Terraform Infrastucture

### 2.1: Terraform State

```console
$ STUDENT=$(.lab/handle.sh)
$ ACCOUNT_ID=$(aws sts get-caller-identity \
    --query Account \
    --output text)
$ BUCKET_NAME="votingapp-tfstate-${STUDENT}-${ACCOUNT_ID}"
$ echo $BUCKET_NAME
votingapp-tfstate-dev-delorian-686699774218
```

| Parameter           | Value                                       |
| ------------------- | ------------------------------------------- |
| Backend Type        | S3                                          |
| Bucket Name         | votingapp-tfstate-dev-delorian-686699774218 |
| Region              | us-east-1                                   |
| State Key           | terraform.tfstate                           |
| Versioning          | Enabled                                     |
| Encryption          | SSE-S3 (AES256)                             |
| Block Public Access | Enabled                                     |
| State Locking       | use_lockfile = true                         |

Create S3 bucket:

```console
$ aws s3api create-bucket \
    --bucket "$BUCKET_NAME" \
    --region us-east-1
{
    "Location": "/votingapp-tfstate-dev-delorian-686699774218",
    "BucketArn": "arn:aws:s3:::votingapp-tfstate-dev-delorian-686699774218"
}
```

Block public access:

```console
$ aws s3api put-public-access-block \
    --bucket "$BUCKET_NAME" \
    --public-access-block-configuration \
    "BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true"
```

Access Control List (ACL) and Bucket Policy:

| Parameter             | Description                                  |
| --------------------- | -------------------------------------------- |
| BlockPublicAcls       | Blocks new public ACLs                       |
| IgnorePublicAcls      | Ignores public permissions in existing ACLs  |
| BlockPublicPolicy     | Blocks new public bucket policies            |
| RestrictPublicBuckets | Restricts access when a public policy exists |

Enable versioning:

```console
$ aws s3api put-bucket-versioning \
    --bucket "$BUCKET_NAME" \
    --versioning-configuration Status=Enabled
```

Enable encryption:

```console
$ aws s3api put-bucket-encryption \
    --bucket "$BUCKET_NAME" \
    --server-side-encryption-configuration \
    '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}'
```

Add tags:

```console
$ aws s3api put-bucket-tagging \
    --bucket "$BUCKET_NAME" \
    --tagging "TagSet=[{Key=Project,Value=votingapp},{Key=student,Value=${STUDENT}}]"
```

Check:

```console
$ aws s3api get-public-access-block \
    --bucket "$BUCKET_NAME"

aws s3api get-bucket-versioning \
    --bucket "$BUCKET_NAME"

aws s3api get-bucket-encryption \
    --bucket "$BUCKET_NAME"
{
    "PublicAccessBlockConfiguration": {
        "BlockPublicAcls": true,
        "IgnorePublicAcls": true,
        "BlockPublicPolicy": true,
        "RestrictPublicBuckets": true
    }
}
{
    "Status": "Enabled"
}
{
    "ServerSideEncryptionConfiguration": {
        "Rules": [
            {
                "ApplyServerSideEncryptionByDefault": {
                    "SSEAlgorithm": "AES256"
                },
                "BucketKeyEnabled": false,
                "BlockedEncryptionTypes": {
                    "EncryptionType": [
                        "SSE-C"
                    ]
                }
            }
        ]
    }
}
```

| Parameter             | Expected | Actual  | Status |
| --------------------- | -------- | ------- | ------ |
| BlockPublicAcls       | true     | true    | PASS   |
| IgnorePublicAcls      | true     | true    | PASS   |
| BlockPublicPolicy     | true     | true    | PASS   |
| RestrictPublicBuckets | true     | true    | PASS   |
| Versioning            | Enabled  | Enabled | PASS   |
| Encryption            | AES256   | AES256  | PASS   |

### 2.2: Terraform Backend Configuration

Update `terraform/providers.tf` with

```hcl
backend "s3" {
    encrypt      = true
    use_lockfile = true
}
```

Partial Backend Configuration

```console
$ cat > terraform/backend.tfbackend <<EOF
bucket = "${BUCKET_NAME}"
key    = "terraform.tfstate"
region = "us-east-1"
EOF
```

Terraform Init

```console
$ terraform -chdir=terraform init \
    -backend-config=backend.tfbackend
Initializing the backend...

Successfully configured the backend "s3"! Terraform will automatically
use this backend unless the backend configuration changes.

Initializing provider plugins...
- Finding hashicorp/local versions matching "~> 2.5"...
- Finding hashicorp/external versions matching "~> 2.3"...
- Finding hashicorp/aws versions matching "~> 6.0"...
- Finding hashicorp/tls versions matching "~> 4.0"...
- Installing hashicorp/local v2.9.1...
- Installed hashicorp/local v2.9.1 (signed by HashiCorp)
- Installing hashicorp/external v2.4.2...
- Installed hashicorp/external v2.4.2 (signed by HashiCorp)
- Installing hashicorp/aws v6.75.0...
- Installed hashicorp/aws v6.75.0 (signed by HashiCorp)
- Installing hashicorp/tls v4.4.2...
- Installed hashicorp/tls v4.4.2 (signed by HashiCorp)

Terraform has created a lock file .terraform.lock.hcl to record the provider
selections it made above. Include this file in your version control repository
so that Terraform can guarantee to make the same selections by default when
you run "terraform init" in the future.

Terraform has been successfully initialized!

You may now begin working with Terraform. Try running "terraform plan" to see
any changes that are required for your infrastructure. All Terraform commands
should now work.

If you ever set or change modules or backend configuration for Terraform,
rerun this command to reinitialize your working directory. If you forget, other
commands will detect it and remind you to do so if necessary.
```

### 2.3: Terraform Variables & Providers

#### Input Variables

| Variable             | Type   | Default Value |
| -------------------- | ------ | ------------- |
| region               | string | us-east-1     |
| vpc_cidr             | string | 10.40.0.0/16  |
| public_subnet_cidr   | string | 10.40.1.0/24  |
| worker_subnet_cidr   | string | 10.40.11.0/24 |
| data_subnet_cidr     | string | 10.40.21.0/24 |
| web_instance_type    | string | t3.small      |
| worker_instance_type | string | t3.medium     |
| data_instance_type   | string | t3.micro      |
| root_volume_size     | number | 20            |
| admin_cidr           | string | No default    |

Update `terraform/variables.tf` with

```hcl
variable "region" {
  description = "AWS region for project infrastructure"
  type        = string
  default     = "us-east-1"
}

variable "vpc_cidr" {
  description = "CIDR block for the project VPC"
  type        = string
  default     = "10.40.0.0/16"
}

variable "public_subnet_cidr" {
  description = "CIDR block for the public web subnet"
  type        = string
  default     = "10.40.1.0/24"
}

variable "worker_subnet_cidr" {
  description = "CIDR block for the private worker subnet"
  type        = string
  default     = "10.40.11.0/24"
}

variable "data_subnet_cidr" {
  description = "CIDR block for the private data subnet"
  type        = string
  default     = "10.40.21.0/24"
}

variable "web_instance_type" {
  description = "EC2 instance type for the web server"
  type        = string
  default     = "t3.small"
}

variable "worker_instance_type" {
  description = "EC2 instance type for the worker server"
  type        = string
  default     = "t3.medium"
}

variable "data_instance_type" {
  description = "EC2 instance type for the data server"
  type        = string
  default     = "t3.micro"
}

variable "root_volume_size" {
  description = "Root EBS volume size in GiB"
  type        = number
  default     = 20
}

variable "admin_cidr" {
  description = "Administrator public IPv4 CIDR for SSH access"
  type        = string

  validation {
    condition = (
      can(cidrnetmask(var.admin_cidr)) &&
      endswith(var.admin_cidr, "/32")
    )
    error_message = "Admin CIDR must be a valid IPv4 CIDR with a /32 prefix."
  }
}
```

Create `terraform/terraform.tfvars` with my IP address

```console
$ cat > terraform/terraform.tfvars <<EOF
admin_cidr = "$(curl -fsS https://checkip.amazonaws.com)/32"
EOF
```

| File              | Purpose                        |
| ----------------- | ------------------------------ |
| providers.tf      | Provider and backend settings  |
| backend.tfbackend | S3 backend connection settings |
| variables.tf      | Input variable declarations    |
| terraform.tfvars  | Input variable values          |

### 2.4: Terraform SSH Key Pair

#### Architecture & Parameters

| Parameter         | Value                     |
| ----------------- | ------------------------- |
| Key Algorithm     | ED25519                   |
| Key Size          | 256 bits (public key)     |
| AWS Key Pair Name | votingapp-dev-delorian    |
| Local Private Key | votingapp.pem             |
| File Permissions  | 0600                      |
| Managed by        | Terraform                 |
| Used by           | Web, Worker, Data Servers |

Update `terraform/keypair.tf` with

```hcl
# Generate ED25519 SSH key pair

resource "tls_private_key" "ssh" {
  algorithm = "ED25519"
}

# Register public key in AWS

resource "aws_key_pair" "ssh" {
  key_name   = "votingapp-${local.student}"
  public_key = tls_private_key.ssh.public_key_openssh
}

# Save private key locally

resource "local_sensitive_file" "ssh" {
  content         = tls_private_key.ssh.private_key_openssh
  filename        = "${path.module}/../votingapp.pem"
  file_permission = "0600"
}
```

AWS Key Pair

| Component    | Meaning             |
| ------------ | ------------------- |
| aws_key_pair | Resource type       |
| ssh          | Local resource name |

Local Sensitive File

| Component          | Meaning             |
| ------------------ | ------------------- |
| tls_private_key    | Resource type       |
| ssh                | Local resource name |
| public_key_openssh | Computed attribute  |

### 2.5: VPC & Subnets

| Resource      | CIDR Block    | Auto-assign Public IPv4 |
| ------------- | ------------- | ----------------------- |
| VPC           | 10.40.0.0/16  | N/A                     |
| Public Subnet | 10.40.1.0/24  | Yes                     |
| Worker Subnet | 10.40.11.0/24 | No                      |
| Data Subnet   | 10.40.21.0/24 | No                      |

Update `terraform/network.tf` with

```hcl
# Availability Zone

data "aws_availability_zones" "available" {
  state = "available"
}

# VPC

resource "aws_vpc" "main" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name = "votingapp-vpc-${local.student}"
  }
}

# Public Subnet

resource "aws_subnet" "public" {
  vpc_id                  = aws_vpc.main.id
  cidr_block              = var.public_subnet_cidr
  availability_zone       = data.aws_availability_zones.available.names[0]
  map_public_ip_on_launch = true

  tags = {
    Name = "votingapp-public-${local.student}"
  }
}

# Private Worker Subnet

resource "aws_subnet" "worker" {
  vpc_id                  = aws_vpc.main.id
  cidr_block              = var.worker_subnet_cidr
  availability_zone       = data.aws_availability_zones.available.names[0]
  map_public_ip_on_launch = false

  tags = {
    Name = "votingapp-worker-${local.student}"
  }
}

# Private Data Subnet

resource "aws_subnet" "data" {
  vpc_id                  = aws_vpc.main.id
  cidr_block              = var.data_subnet_cidr
  availability_zone       = data.aws_availability_zones.available.names[0]
  map_public_ip_on_launch = false

  tags = {
    Name = "votingapp-data-${local.student}"
  }
}
```

### 2.6: Internet Gateway, NAT Gateway & Route Tables

#### Internet Gateway

Add to `terraform/network.tf`

```hcl
# Internet Gateway (IGW)

resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "votingapp-igw-${local.student}"
  }
}
```

#### Elastic IP (EIP)

```hcl
# Elastic IP for NAT Gateway

resource "aws_eip" "nat" {
  domain = "vpc"

  tags = {
    Name = "votingapp-nat-eip-${local.student}"
  }
}
```

#### NAT Gateway

```hcl
# NAT Gateway

resource "aws_nat_gateway" "main" {
  allocation_id = aws_eip.nat.id
  subnet_id     = aws_subnet.public.id

  depends_on = [aws_internet_gateway.main]

  tags = {
    Name = "votingapp-nat-${local.student}"
  }
}
```

#### Public Route Table (with Inline Route Block)

- Route Table: Where are the rules stored?
- Route: Where should the traffic go?

```hcl
# Public Route Table (with Inline Route Block)

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.main.id
  }

  tags = {
    Name = "votingapp-public-rt-${local.student}"
  }
}
```

| Destination  | Target           | Created by |
| ------------ | ---------------- | ---------- |
| 10.40.0.0/16 | local            | AWS        |
| 0.0.0.0/0    | Internet Gateway | Terraform  |

#### Route Table Association

- Route Table Association: Who uses these rules?

```hcl
resource "aws_route_table_association" "public" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}
```

| Destination  | Target           |
| ------------ | ---------------- |
| 10.40.0.0/16 | local            |
| 0.0.0.0/0    | Internet Gateway |

#### Private Route Table

```hcl
# Private Route Table

resource "aws_route_table" "private" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.main.id
  }

  tags = {
    Name = "votingapp-private-rt-${local.student}"
  }
}
```

#### Route Table Associations

```hcl
# Route Table Associations

resource "aws_route_table_association" "worker" {
  subnet_id      = aws_subnet.worker.id
  route_table_id = aws_route_table.private.id
}

resource "aws_route_table_association" "data" {
  subnet_id      = aws_subnet.data.id
  route_table_id = aws_route_table.private.id
}
```

### 2.7: Security Groups

Update `terraform/security.tf` with

```hcl
# Web Security Group

resource "aws_security_group" "web" {
  name        = "votingapp-web-${local.student}"
  description = "Security group for the web server"
  vpc_id      = aws_vpc.main.id

  tags = {
    Name = "votingapp-web-sg-${local.student}"
  }
}

# Worker Security Group

resource "aws_security_group" "worker" {
  name        = "votingapp-worker-${local.student}"
  description = "Security group for the worker server"
  vpc_id      = aws_vpc.main.id

  tags = {
    Name = "votingapp-worker-sg-${local.student}"
  }
}

# Data Security Group

resource "aws_security_group" "data" {
  name        = "votingapp-data-${local.student}"
  description = "Security group for the data server"
  vpc_id      = aws_vpc.main.id

  tags = {
    Name = "votingapp-data-sg-${local.student}"
  }
}
```

| Security Group | Associated Instance |
| -------------- | ------------------- |
| Web SG         | web-server          |
| Worker SG      | worker-server       |
| Data SG        | data-server         |

#### Web Security Group: Ingress Rules

```hcl
# SSH from administrator

resource "aws_vpc_security_group_ingress_rule" "web_ssh" {
  security_group_id = aws_security_group.web.id
  description       = "SSH from administrator"
  cidr_ipv4         = var.admin_cidr
  ip_protocol       = "tcp"
  from_port         = 22
  to_port           = 22
}

# HTTP access to Vote

resource "aws_vpc_security_group_ingress_rule" "web_vote" {
  security_group_id = aws_security_group.web.id
  description       = "Public access to Vote"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
}

# HTTP access to Result

resource "aws_vpc_security_group_ingress_rule" "web_result" {
  security_group_id = aws_security_group.web.id
  description       = "Public access to Result"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = 8080
  to_port           = 8080
}
```

| Parameter         | Purpose                   |
| ----------------- | ------------------------- |
| security_group_id | Security Group to modify  |
| description       | Description of the rule   |
| cidr_ipv4         | Allowed source IPv4 range |
| ip_protocol       | Network protocol          |
| from_port         | Start of the port range   |
| to_port           | End of the port range     |

#### Worker Security Group: Ingress Rules

```hcl
# SSH from Web Server

resource "aws_vpc_security_group_ingress_rule" "worker_ssh" {
  security_group_id            = aws_security_group.worker.id
  description                  = "SSH from web server"
  referenced_security_group_id = aws_security_group.web.id
  ip_protocol                  = "tcp"
  from_port                    = 22
  to_port                      = 22
}
```

#### Data Security Group: Ingress Rules

```hcl
# SSH from Web Server

resource "aws_vpc_security_group_ingress_rule" "data_ssh" {
  security_group_id            = aws_security_group.data.id
  description                  = "SSH from web server"
  referenced_security_group_id = aws_security_group.web.id
  ip_protocol                  = "tcp"
  from_port                    = 22
  to_port                      = 22
}

# Redis from Web Server

resource "aws_vpc_security_group_ingress_rule" "data_redis_web" {
  security_group_id            = aws_security_group.data.id
  description                  = "Redis from web server"
  referenced_security_group_id = aws_security_group.web.id
  ip_protocol                  = "tcp"
  from_port                    = 6379
  to_port                      = 6379
}

# Redis from Worker Server

resource "aws_vpc_security_group_ingress_rule" "data_redis_worker" {
  security_group_id            = aws_security_group.data.id
  description                  = "Redis from worker server"
  referenced_security_group_id = aws_security_group.worker.id
  ip_protocol                  = "tcp"
  from_port                    = 6379
  to_port                      = 6379
}

# PostgreSQL from Web Server

resource "aws_vpc_security_group_ingress_rule" "data_postgres_web" {
  security_group_id            = aws_security_group.data.id
  description                  = "PostgreSQL from web server"
  referenced_security_group_id = aws_security_group.web.id
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
}

# PostgreSQL from Worker Server

resource "aws_vpc_security_group_ingress_rule" "data_postgres_worker" {
  security_group_id            = aws_security_group.data.id
  description                  = "PostgreSQL from worker server"
  referenced_security_group_id = aws_security_group.worker.id
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
}
```

| Application | Destination | Port | Operation          |
| ----------- | ----------- | ---- | ------------------ |
| Vote        | Redis       | 6379 | Push votes         |
| Worker      | Redis       | 6379 | Consume votes      |
| Worker      | PostgreSQL  | 5432 | Store votes        |
| Result      | PostgreSQL  | 5432 | Read voting totals |

#### Egress Rules

```hcl
# Web outbound traffic

resource "aws_vpc_security_group_egress_rule" "web_all" {
  security_group_id = aws_security_group.web.id
  description       = "Allow all outbound IPv4 traffic"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}

# Worker outbound traffic

resource "aws_vpc_security_group_egress_rule" "worker_all" {
  security_group_id = aws_security_group.worker.id
  description       = "Allow all outbound IPv4 traffic"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}

# Data outbound traffic

resource "aws_vpc_security_group_egress_rule" "data_all" {
  security_group_id = aws_security_group.data.id
  description       = "Allow all outbound IPv4 traffic"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}
```

Security Groups are Stateful

### 2.8: EC2 Instances & IMDSv2

#### EC2 Configuration

| Parameter      | Web Server   | Worker Server | Data Server  |
| -------------- | ------------ | ------------- | ------------ |
| Instance Type  | t3.small     | t3.medium     | t3.micro     |
| vCPU           | 2            | 2             | 2            |
| RAM            | 2 GiB        | 4 GiB         | 1 GiB        |
| OS             | Ubuntu 24.04 | Ubuntu 24.04  | Ubuntu 24.04 |
| Architecture   | x86_64       | x86_64        | x86_64       |
| Root Volume    | 20 GiB       | 20 GiB        | 20 GiB       |
| Volume Type    | gp3          | gp3           | gp3          |
| EBS Encryption | Enabled      | Enabled       | Enabled      |
| Public IP      | Yes          | No            | No           |
| IMDSv2         | Required     | Required      | Required     |
| SSH Key        | Shared       | Shared        | Shared       |

#### AMI Data Source

Update `terraform/servers.tf` with

```hcl
# Ubuntu Server 24.04 LTS AMI

data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"]

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }

  filter {
    name   = "architecture"
    values = ["x86_64"]
  }

  filter {
    name   = "state"
    values = ["available"]
  }
}
```

- 099720109477 = AWS Account ID of Canonical
- `noble` = Ubuntu 24.04 LTS

#### Web Server

```hcl
# Web Server

resource "aws_instance" "web" {
  ami           = data.aws_ami.ubuntu.id
  instance_type = var.web_instance_type

  subnet_id                   = aws_subnet.public.id
  vpc_security_group_ids      = [aws_security_group.web.id]
  associate_public_ip_address = true

  key_name = aws_key_pair.ssh.key_name

  root_block_device {
    volume_size           = var.root_volume_size
    volume_type           = "gp3"
    encrypted             = true
    delete_on_termination = true
  }

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  volume_tags = {
    Name = "votingapp-web-root-${local.student}"
  }

  tags = {
    Name = "web-server"
  }
}
```

| Parameter                   | Purpose                      |
| --------------------------- | ---------------------------- |
| ami                         | Operating system image       |
| instance_type               | EC2 hardware configuration   |
| subnet_id                   | Target subnet                |
| vpc_security_group_ids      | Associated security groups   |
| associate_public_ip_address | Assign a public IPv4 address |
| key_name                    | SSH key pair                 |
| root_block_device           | Root EBS configuration       |
| metadata_options            | IMDS configuration           |
| volume_tags                 | EBS volume tags              |

#### Worker Server

```hcl
# Worker Server

resource "aws_instance" "worker" {
  ami           = data.aws_ami.ubuntu.id
  instance_type = var.worker_instance_type

  subnet_id                   = aws_subnet.worker.id
  vpc_security_group_ids      = [aws_security_group.worker.id]
  associate_public_ip_address = false

  key_name = aws_key_pair.ssh.key_name

  root_block_device {
    volume_size           = var.root_volume_size
    volume_type           = "gp3"
    encrypted             = true
    delete_on_termination = true
  }

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  volume_tags = {
    Name = "votingapp-worker-root-${local.student}"
  }

  tags = {
    Name = "worker-server"
  }
}
```

#### Data Server

```hcl
# Data Server

resource "aws_instance" "data" {
  ami           = data.aws_ami.ubuntu.id
  instance_type = var.data_instance_type

  subnet_id                   = aws_subnet.data.id
  vpc_security_group_ids      = [aws_security_group.data.id]
  associate_public_ip_address = false

  key_name = aws_key_pair.ssh.key_name

  root_block_device {
    volume_size           = var.root_volume_size
    volume_type           = "gp3"
    encrypted             = true
    delete_on_termination = true
  }

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  volume_tags = {
    Name = "votingapp-data-root-${local.student}"
  }

  tags = {
    Name = "data-server"
  }
}
```
#### IMDSv2

IMDSv2:
- IMDSv2 = Instance Metadata Service Version 2
- AWS Service gets information about itself
- Via Link-Local IP Address: 169.254.169.254

```                              
                 ---PUT Request--->      
EC2              <--Session Token--     IMDS
Applocation      ---GET + Token--->     169.254.169.254
                 <----Metadata-----
```

We use the following block for each EC2 instance

```hcl
metadata_options {
  http_endpoint               = "enabled"
  http_tokens                 = "required"
  http_put_response_hop_limit = 1
}
```

### 2.9: Terraform Outputs

Update `terraform/outputs.tf` with

```hcl
# Web Server Public IP

output "web_public_ip" {
  description = "Public IPv4 address of the web server"
  value       = aws_instance.web.public_ip
}

# Web Server Private IP

output "web_private_ip" {
  description = "Private IPv4 address of the web server"
  value       = aws_instance.web.private_ip
}

# Worker Server Private IP

output "worker_private_ip" {
  description = "Private IPv4 address of the worker server"
  value       = aws_instance.worker.private_ip
}

# Data Server Private IP

output "data_private_ip" {
  description = "Private IPv4 address of the data server"
  value       = aws_instance.data.private_ip
}

# Vote Application URL

output "vote_url" {
  description = "Public URL of the Vote application"
  value       = "http://${aws_instance.web.public_ip}"
}

# Result Application URL

output "result_url" {
  description = "Public URL of the Result application"
  value       = "http://${aws_instance.web.public_ip}:8080"
}
```

### 2.10: Validate, Plan & Apply

```console
$ terraform -chdir=terraform fmt
```

```console
$ terraform -chdir=terraform validate
Success! The configuration is valid.
```

```console
$ terraform -chdir=terraform plan -out=tfplan
...

Plan: 33 to add, 0 to change, 0 to destroy.

...
```

```console
$ terraform -chdir=terraform apply tfplan
...

Apply complete! Resources: 33 added, 0 changed, 0 destroyed.

Outputs:

data_private_ip = "10.40.21.28"
result_url = "http://184.193.41.123:8080"
vote_url = "http://184.193.41.123"
web_private_ip = "10.40.1.75"
web_public_ip = "184.193.41.123"
worker_private_ip = "10.40.11.168"
```

| Server | Instance Type | Private IP   | Public IP      |
| ------ | ------------- | ------------ | -------------- |
| Web    | t3.small      | 10.40.1.75   | 184.193.41.123 |
| Worker | t3.medium     | 10.40.11.168 | None           |
| Data   | t3.micro      | 10.40.21.28  | None           |

#### Infrastructure Verification

```console
$ aws ec2 describe-instances \
  --region us-east-1 \
  --filters \
    "Name=tag:Project,Values=votingapp" \
    "Name=tag:student,Values=$(.lab/handle.sh)" \
    "Name=instance-state-name,Values=running" \
  --query 'Reservations[].Instances[].{
    Name:Tags[?Key==`Name`]|[0].Value,
    Type:InstanceType,
    State:State.Name,
    PublicIP:PublicIpAddress,
    PrivateIP:PrivateIpAddress,
    HttpTokens:MetadataOptions.HttpTokens
  }' \
  --output table \
  --no-cli-pager
-------------------------------------------------------------------------------------------
|                                    DescribeInstances                                    |
+------------+----------------+---------------+-----------------+-----------+-------------+
| HttpTokens |     Name       |   PrivateIP   |    PublicIP     |   State   |    Type     |
+------------+----------------+---------------+-----------------+-----------+-------------+
|  required  |  data-server   |  10.40.21.28  |  None           |  running  |  t3.micro   |
|  required  |  web-server    |  10.40.1.75   |  184.193.41.123 |  running  |  t3.small   |
|  required  |  worker-server |  10.40.11.168 |  None           |  running  |  t3.medium  |
+------------+----------------+---------------+-----------------+-----------+-------------+
```

## Phase 3: SSH Connectivity

### 3.1: Generate SSH Configuration

```console
$ WEB_IP=$(terraform -chdir=terraform output -raw web_public_ip)
WORKER_IP=$(terraform -chdir=terraform output -raw worker_private_ip)
DATA_IP=$(terraform -chdir=terraform output -raw data_private_ip)
PROJECT_DIR=$(pwd)
```

Create `ssh_config`:

```console
$ cat > ssh_config <<EOF
Host votingapp-*
    User ubuntu
    IdentityFile ${PROJECT_DIR}/votingapp.pem
    IdentitiesOnly yes
    UserKnownHostsFile ${PROJECT_DIR}/.known_hosts
    StrictHostKeyChecking accept-new
    ServerAliveInterval 30
    ServerAliveCountMax 3

Host votingapp-web
    HostName ${WEB_IP}

Host votingapp-worker
    HostName ${WORKER_IP}
    ProxyJump votingapp-web

Host votingapp-data
    HostName ${DATA_IP}
    ProxyJump votingapp-web
EOF

chmod 600 ssh_config
```

| Parameter             | Purpose                               |
| --------------------- | ------------------------------------- |
| Host                  | SSH connection alias or pattern       |
| HostName              | Actual destination IP address         |
| User                  | Remote Linux user                     |
| IdentityFile          | Path to the private SSH key           |
| IdentitiesOnly        | Use explicitly configured identities  |
| UserKnownHostsFile    | Project-specific known hosts file     |
| StrictHostKeyChecking | Host key verification policy          |
| ProxyJump             | Intermediate SSH jump host            |
| ServerAliveInterval   | Keepalive interval in seconds         |
| ServerAliveCountMax   | Maximum unanswered keepalive messages |

### 3.2: SSH Connection to Web Server

```console
$ ssh -F ssh_config votingapp-web
Warning: Permanently added '184.193.41.123' (ED25519) to the list of known hosts.
Welcome to Ubuntu 24.04.5 LTS (GNU/Linux 7.0.0-1021-aws x86_64)

 * Documentation:  https://help.ubuntu.com
 * Management:     https://landscape.canonical.com
 * Support:        https://ubuntu.com/pro

 System information as of Mon Dec 14 20:44:26 UTC 2026

  System load:  0.0                Temperature:           -273.1 C
  Usage of /:   10.6% of 18.33GB   Processes:             116
  Memory usage: 13%                Users logged in:       0
  Swap usage:   0%                 IPv4 address for ens5: 10.40.1.75

Expanded Security Maintenance for Applications is not enabled.

0 updates can be applied immediately.

Enable ESM Apps to receive additional future security updates.
See https://ubuntu.com/esm or run: sudo pro status



The programs included with the Ubuntu system are free software;
the exact distribution terms for each program are described in the
individual files in /usr/share/doc/*/copyright.

Ubuntu comes with ABSOLUTELY NO WARRANTY, to the extent permitted by
applicable law.

To run a command as administrator (user "root"), use "sudo <command>".
See "man sudo_root" for details.

ubuntu@ip-10-40-1-75:~$ hostname
ip-10-40-1-75
ubuntu@ip-10-40-1-75:~$ exit
logout
Connection to 184.193.41.123 closed.
```

### 3.3: SSH ProxyJump to Worker and Data Servers

#### Worker Server

```console
$ ssh -F ssh_config votingapp-worker
Warning: Permanently added '10.40.11.168' (ED25519) to the list of known hosts.
Welcome to Ubuntu 24.04.5 LTS (GNU/Linux 7.0.0-1021-aws x86_64)

 * Documentation:  https://help.ubuntu.com
 * Management:     https://landscape.canonical.com
 * Support:        https://ubuntu.com/pro

 System information as of Mon Dec 14 20:47:34 UTC 2026

  System load:  0.0                Temperature:           -273.1 C
  Usage of /:   10.6% of 18.33GB   Processes:             115
  Memory usage: 7%                 Users logged in:       0
  Swap usage:   0%                 IPv4 address for ens5: 10.40.11.168

Expanded Security Maintenance for Applications is not enabled.

0 updates can be applied immediately.

Enable ESM Apps to receive additional future security updates.
See https://ubuntu.com/esm or run: sudo pro status



The programs included with the Ubuntu system are free software;
the exact distribution terms for each program are described in the
individual files in /usr/share/doc/*/copyright.

Ubuntu comes with ABSOLUTELY NO WARRANTY, to the extent permitted by
applicable law.

To run a command as administrator (user "root"), use "sudo <command>".
See "man sudo_root" for details.

ubuntu@ip-10-40-11-168:~$ hostname
ip-10-40-11-168
ubuntu@ip-10-40-11-168:~$ exit
logout
Connection to 10.40.11.168 closed.
```

#### Data Server

```console
$ ssh -F ssh_config votingapp-data
Warning: Permanently added '10.40.21.28' (ED25519) to the list of known hosts.
Welcome to Ubuntu 24.04.5 LTS (GNU/Linux 7.0.0-1021-aws x86_64)

 * Documentation:  https://help.ubuntu.com
 * Management:     https://landscape.canonical.com
 * Support:        https://ubuntu.com/pro

 System information as of Mon Dec 14 20:51:00 UTC 2026

  System load:  0.0                Temperature:           -273.1 C
  Usage of /:   10.6% of 18.33GB   Processes:             116
  Memory usage: 26%                Users logged in:       0
  Swap usage:   0%                 IPv4 address for ens5: 10.40.21.28

 * Ubuntu Pro delivers the most comprehensive open source security and
   compliance features.

   https://ubuntu.com/aws/pro

Expanded Security Maintenance for Applications is not enabled.

0 updates can be applied immediately.

Enable ESM Apps to receive additional future security updates.
See https://ubuntu.com/esm or run: sudo pro status



The programs included with the Ubuntu system are free software;
the exact distribution terms for each program are described in the
individual files in /usr/share/doc/*/copyright.

Ubuntu comes with ABSOLUTELY NO WARRANTY, to the extent permitted by
applicable law.

To run a command as administrator (user "root"), use "sudo <command>".
See "man sudo_root" for details.

ubuntu@ip-10-40-21-28:~$ hostname
ip-10-40-21-28
ubuntu@ip-10-40-21-28:~$ exit
logout
Connection to 10.40.21.28 closed.
```

### 3.4: Network Verification

#### Public IP of NAT Gateway

```console
$ aws ec2 describe-nat-gateways \
  --region us-east-1 \
  --nat-gateway-ids nat-0120b4ee77074e9c2 \
  --query 'NatGateways[0].NatGatewayAddresses[].PublicIp' \
  --output text \
  --no-cli-pager
54.152.90.130
```

#### Internet Access on Worker Server

```console
$ ssh -F ssh_config votingapp-worker \
  'curl -fsS --max-time 10 https://checkip.amazonaws.com'
54.152.90.130
```

#### Internet Access on Data Server

```console
$ ssh -F ssh_config votingapp-data \
  'curl -fsS --max-time 10 https://checkip.amazonaws.com'
54.152.90.130
```

## Terraform Destroy & Teardown

```console
$ terraform -chdir=terraform destroy
...
Destroy complete! Resources: 33 destroyed.
```

Force-delete three files

```console
$ rm -f terraform/tfplan ssh_config .known_hosts
```

```console
$ ./verify-teardown.sh
Checking account 686699774218, region us-east-1
Your handle: dev-delorian
PASS  no running or stopped EC2 instance tagged Project=votingapp and student=dev-delorian
PASS  no NAT Gateway left (they bill every hour)
PASS  no Elastic IP tagged Project=votingapp
PASS  no VPC tagged Project=votingapp
PASS  no Route 53 private zone of yours (Project=votingapp, student=dev-delorian) left
PASS  no DHCP options set tagged Project=votingapp
PASS  no key pair tagged Project=votingapp and student=dev-delorian
PASS  no EBS volume tagged Project=votingapp and student=dev-delorian
FAIL  nothing else tagged Project=votingapp and student=dev-delorian is left (any type, any service)
PASS  no private key (*.pem) or .secrets/ folder left in this repository

NOT CLEAN: 1 leftover(s). Remove them and run this again.
```

FAIL on S3 State Bucket

# Day 2

## Infrastructure Rebuild

### Admin IP

```console
$ cat > terraform/terraform.tfvars <<EOF
admin_cidr = "$(curl -fsS https://checkip.amazonaws.com)/32"
EOF
```

### Terraform Plan

```console
$ terraform -chdir=terraform plan -out=tfplan
...

Plan: 33 to add, 0 to change, 0 to destroy.

...
```

### Terraform Apply

```console
$ terraform -chdir=terraform apply tfplan
...

Apply complete! Resources: 33 added, 0 changed, 0 destroyed.

Outputs:

data_private_ip = "10.40.21.125"
result_url = "http://98.80.198.126:8080"
vote_url = "http://98.80.198.126"
web_private_ip = "10.40.1.124"
web_public_ip = "98.80.198.126"
worker_private_ip = "10.40.11.132"
```

### Regenerate SSH Configuration

```console
$ WEB_IP=$(terraform -chdir=terraform output -raw web_public_ip)
WORKER_IP=$(terraform -chdir=terraform output -raw worker_private_ip)
DATA_IP=$(terraform -chdir=terraform output -raw data_private_ip)
PROJECT_DIR=$(pwd)
```

```console
cat > ssh_config <<EOF
Host votingapp-*
    User ubuntu
    IdentityFile ${PROJECT_DIR}/votingapp.pem
    IdentitiesOnly yes
    UserKnownHostsFile ${PROJECT_DIR}/.known_hosts
    StrictHostKeyChecking accept-new
    ServerAliveInterval 30
    ServerAliveCountMax 3

Host votingapp-web
    HostName ${WEB_IP}

Host votingapp-worker
    HostName ${WORKER_IP}
    ProxyJump votingapp-web

Host votingapp-data
    HostName ${DATA_IP}
    ProxyJump votingapp-web
EOF

chmod 600 ssh_config
```

## Phase 4: PostgreSQL & Redis

```console
$ ssh -F ssh_config votingapp-data
Warning: Permanently added '98.80.198.126' (ED25519) to the list of known hosts.
Warning: Permanently added '10.40.21.125' (ED25519) to the list of known hosts.
Welcome to Ubuntu 24.04.5 LTS (GNU/Linux 7.0.0-1021-aws x86_64)

 * Documentation:  https://help.ubuntu.com
 * Management:     https://landscape.canonical.com
 * Support:        https://ubuntu.com/pro

 System information as of Tue Dec 15 08:55:45 UTC 2026

  System load:  0.1                Temperature:           -273.1 C
  Usage of /:   10.6% of 18.33GB   Processes:             117
  Memory usage: 26%                Users logged in:       0
  Swap usage:   0%                 IPv4 address for ens5: 10.40.21.125

Expanded Security Maintenance for Applications is not enabled.

0 updates can be applied immediately.

Enable ESM Apps to receive additional future security updates.
See https://ubuntu.com/esm or run: sudo pro status



The programs included with the Ubuntu system are free software;
the exact distribution terms for each program are described in the
individual files in /usr/share/doc/*/copyright.

Ubuntu comes with ABSOLUTELY NO WARRANTY, to the extent permitted by
applicable law.

To run a command as administrator (user "root"), use "sudo <command>".
See "man sudo_root" for details.

ubuntu@ip-10-40-21-125:~$
```

### 4.1: PostgreSQL Installation and Configuration

Install PostgreSQL

```console
ubuntu@ip-10-40-21-125:~$ sudo apt update
```

```console
ubuntu@ip-10-40-21-125:~$ sudo apt install -y postgresql postgresql-client
```

#### PostgreSQL Cluster

```console
ubuntu@ip-10-40-21-125:~$ pg_lsclusters
Ver Cluster Port Status Owner    Data directory              Log file
16  main    5432 online postgres /var/lib/postgresql/16/main /var/log/postgresql/postgresql-16-main.log
```

| Parameter      | Value                       |
| -------------- | --------------------------- |
| Version        | PostgreSQL 16               |
| Cluster        | main                        |
| Port           | 5432                        |
| Status         | online                      |
| Owner          | postgres                    |
| Data Directory | /var/lib/postgresql/16/main |
| Private IP     | 10.40.21.125                |

#### PostgreSQL Network Access

Configure `listen_addresses`

```console
ubuntu@ip-10-40-21-125:~$ sudo -u postgres psql -c "ALTER SYSTEM SET listen_addresses = 'localhost,10.40.21.125';"
ALTER SYSTEM
```

Settings are saved in `/var/lib/postgresql/16/main/postgresql.auto.conf`.

Restart PostgreSQL

```console
ubuntu@ip-10-40-21-125:~$ sudo systemctl restart postgresql@16-main
```

#### PostgreSQL Client Authentication

Get Private IPs of Web Server and Worker Server via another terminal.

Terminal B

```console
$ terraform -chdir=terraform output -raw web_private_ip
echo
terraform -chdir=terraform output -raw worker_private_ip
echo
10.40.1.124
10.40.11.132
```

| Server        | Private IP   |
| ------------- | ------------ |
| Web Server    | 10.40.1.124  |
| Worker Server | 10.40.11.132 |
| Data Server   | 10.40.21.125 |

Configure `pg_hba.conf`.

Terminal A

```console
ubuntu@ip-10-40-21-125:~$ sudo nano /etc/postgresql/16/main/pg_hba.conf
```

Append

```
# Voting Application
host    postgres    postgres    10.40.1.124/32     scram-sha-256
host    postgres    postgres    10.40.11.132/32    scram-sha-256
```

Ctrl+O, Enter, Ctrl+X

Configure Database Password via PostgreSQL Interactive Terminal:

```console
ubuntu@ip-10-40-21-125:~$ sudo -u postgres psql
psql (16.16 (Ubuntu 16.16-0ubuntu0.24.04.1))
Type "help" for help.

postgres=# 
```

```
postgres=# SET password_encryption = 'scram-sha-256';
SET
postgres=# \password postgres
Enter new password for user "postgres": 
Enter it again: 
postgres=# \q
```

Reload PostgreSQL Configuration:

```console
ubuntu@ip-10-40-21-125:~$ sudo systemctl reload postgresql@16-main
```

#### PostgreSQL Connectivity Verification

##### Listening Addresses

```console
ubuntu@ip-10-40-21-125:~$ sudo ss -lntp 'sport = :5432'
State      Recv-Q     Send-Q         Local Address:Port         Peer Address:Port    Process                                 
LISTEN     0          200             10.40.21.125:5432              0.0.0.0:*        users:(("postgres",pid=3964,fd=7))     
LISTEN     0          200                127.0.0.1:5432              0.0.0.0:*        users:(("postgres",pid=3964,fd=6))
```

| Listening Address | Purpose         | Status |
| ----------------- | --------------- | ------ |
| 10.40.21.125:5432 | Private Network | LISTEN |
| 127.0.0.1:5432    | Local Access    | LISTEN |

##### Connectivity from Worker Server

Terminal B

```console
ssh -F ssh_config votingapp-worker
```

Install PostgreSQL Client

```console
ubuntu@ip-10-40-11-132:~$ sudo apt update
ubuntu@ip-10-40-11-132:~$ sudo apt install -y postgresql-client
```

Connect to PostgreSQL:

```console
ubuntu@ip-10-40-11-132:~$ psql -h 10.40.21.125 -p 5432 -U postgres -d postgres -W -c "SELECT 1;"
Password: 
 ?column? 
----------
        1
(1 row)
```

```console
ubuntu@ip-10-40-11-132:~$ exit
logout
Connection to 10.40.11.132 closed.
```

##### Connectivity from Web Server

Terminal B

```console
$ ssh -F ssh_config votingapp-web
```

```console
ubuntu@ip-10-40-1-124:~$ sudo apt update
ubuntu@ip-10-40-1-124:~$ sudo apt install -y postgresql-client
ubuntu@ip-10-40-1-124:~$ psql -h 10.40.21.125 -p 5432 -U postgres -d postgres -W -c "SELECT 1;"
Password: 
 ?column? 
----------
        1
(1 row)

ubuntu@ip-10-40-1-124:~$ exit
logout
Connection to 98.80.198.126 closed.
```

### 4.2: Redis Installation and Configuration

Install Redis

Terminal A

```console
ubuntu@ip-10-40-21-125:~$ sudo apt install -y redis-server redis-tools
```

#### Redis Network Access

```console
ubuntu@ip-10-40-21-125:~$ sudo nano /etc/redis/redis.conf
```

Replace `bind 127.0.0.1 -::1` with `bind 127.0.0.1 10.40.21.125`.

Check/change

```
protected-mode no
port 6379
```

Ctrl+W to search, then set

```
appendonly yes
appendfsync everysec
```

appendonly -> AOF = Append Only File

Ctrl+O, Enter, Ctrl+X

Restart Redis

```console
ubuntu@ip-10-40-21-125:~$ sudo systemctl restart redis-server
```

#### Redis Connectivity Verification

##### Listening Addresses

```console
ubuntu@ip-10-40-21-125:~$ sudo ss -lntp 'sport = :6379'
State     Recv-Q    Send-Q        Local Address:Port         Peer Address:Port    Process                                    
LISTEN    0         511               127.0.0.1:6379              0.0.0.0:*        users:(("redis-server",pid=4780,fd=6))    
LISTEN    0         511            10.40.21.125:6379              0.0.0.0:*        users:(("redis-server",pid=4780,fd=7))
```

##### Connectivity from Worker Server

Terminal B

```console
$ ssh -F ssh_config votingapp-worker
```

Install Redis Client

```console
ubuntu@ip-10-40-11-132:~$ sudo apt install -y redis-tools
```

Check the connection to Redis

```console
ubuntu@ip-10-40-11-132:~$ redis-cli -h 10.40.21.125 -p 6379 PING
PONG
```

```console
ubuntu@ip-10-40-11-132:~$ exit
logout
Connection to 10.40.11.132 closed.
```

##### Connectivity from Web Server

```console
$ ssh -F ssh_config votingapp-web
```

```console
ubuntu@ip-10-40-1-124:~$ sudo apt install -y redis-tools
ubuntu@ip-10-40-1-124:~$ redis-cli -h 10.40.21.125 -p 6379 PING
PONG
$ exit
logout
Connection to 98.80.198.126 closed.
```

### 4.3: systemd Service Configuration

#### Automatic Startup for PostreSQL and Redit

Terminal A

```console
ubuntu@ip-10-40-21-125:~$ sudo systemctl enable postgresql
Synchronizing state of postgresql.service with SysV service script with /usr/lib/systemd/systemd-sysv-install.
Executing: /usr/lib/systemd/systemd-sysv-install enable postgresql
ubuntu@ip-10-40-21-125:~$ sudo systemctl enable redis-server
Synchronizing state of redis-server.service with SysV service script with /usr/lib/systemd/systemd-sysv-install.
Executing: /usr/lib/systemd/systemd-sysv-install enable redis-server
```

#### PostgreSQL Restart Policy

```console
ubuntu@ip-10-40-21-125:~$ sudo mkdir -p /etc/systemd/system/postgresql@16-main.service.d
ubuntu@ip-10-40-21-125:~$ sudo tee /etc/systemd/system/postgresql@16-main.service.d/override.conf > /dev/null <<'EOF'
[Service]
Restart=on-failure
RestartSec=5s
EOF
```

Drop-in Configuration: `/etc/systemd/system/postgresql@16-main.service.d/override.conf`.

#### Redis Restart Policy

```console
ubuntu@ip-10-40-21-125:~$ sudo tee /etc/systemd/system/redis-server.service.d/override.conf > /dev/null <<'EOF'
[Service]
Restart=on-failure
RestartSec=5s
EOF
```

Drop-in Configuration: `/etc/systemd/system/redis-server.service.d/override.conf`.

#### Reload & Restart

```console
ubuntu@ip-10-40-21-125:~$ sudo systemctl daemon-reload
ubuntu@ip-10-40-21-125:~$ sudo systemctl restart postgresql@16-main redis-server
```

### 4.4: Service Health Verification

#### Service Status

Terminal A

```console
$ systemctl is-active postgresql@16-main redis-server
active
active
```

#### Automatic Startup

```console
ubuntu@ip-10-40-21-125:~$ systemctl is-enabled postgresql redis-server
enabled
enabled
```

#### Startup Mode of Cluster

```console
ubuntu@ip-10-40-21-125:~$ cat /etc/postgresql/16/main/start.conf
# Automatic startup configuration
#   auto: automatically start the cluster
#   manual: manual startup with pg_ctlcluster/postgresql@.service only
#   disabled: refuse to start cluster
# See pg_createcluster(1) for details. When running from systemd,
# invoke 'systemctl daemon-reload' after editing this file.

auto
```

#### Restart Policy and Service Users

```console
ubuntu@ip-10-40-21-125:~$ systemctl show postgresql@16-main redis-server \
    -p Id \
    -p User \
    -p Group \
    -p Restart \
    -p RestartUSec
Restart=on-failure
RestartUSec=5s
User=
Group=
Id=postgresql@16-main.service

Restart=on-failure
RestartUSec=5s
User=redis
Group=redis
Id=redis-server.service
```

| Parameter   | PostgreSQL | Redis      | Status |
| ----------- | ---------- | ---------- | ------ |
| Restart     | on-failure | on-failure | PASS   |
| RestartUSec | 5s         | 5s         | PASS   |

#### Last Check

```console
ubuntu@ip-10-40-21-125:~$ sudo -u postgres psql -c "SELECT 1;"
redis-cli PING
 ?column? 
----------
        1
(1 row)

PONG
```

```console
ubuntu@ip-10-40-21-125:~$ exit
logout
Connection to 10.40.21.125 closed.
```

## Phase 5: Application Deployment

### 5.1: Worker Application

Connect to the Worker Server:

```console
ssh -F ssh_config votingapp-worker
```

Install .NET 10 SDK:

```console
ubuntu@ip-10-40-11-132:~$ sudo apt install -y dotnet-sdk-10.0
```

| Component    | Purpose                          |
| ------------ | -------------------------------- |
| .NET SDK     | Build, compile and publish       |
| .NET Runtime | Run compiled applications        |
| NuGet        | Manage .NET package dependencies |
| CLI          | Execute dotnet commands          |

Check:

```console
ubuntu@ip-10-40-11-132:~$ dotnet --version
10.0.116
```

#### Dedicated System User

```console
ubuntu@ip-10-40-11-132:~$ sudo useradd \
    --system \
    --user-group \
    --home-dir /opt/votingapp/worker \
    --no-create-home \
    --shell /usr/sbin/nologin \
    voting-worker
```

| Parameter        | Description                             |
| ---------------- | --------------------------------------- |
| --system         | Create a system account                 |
| --user-group     | Create a group with the same name       |
| --home-dir       | Specify the user's home directory       |
| --no-create-home | Do not automatically create a directory |
| --shell          | Specify the user's login shell          |
| voting-worker    | System username                         |

#### Application Directory

```console
ubuntu@ip-10-40-11-132:~$ sudo mkdir -p /opt/votingapp/worker
ubuntu@ip-10-40-11-132:~$ sudo chown root:voting-worker /opt/votingapp/worker
ubuntu@ip-10-40-11-132:~$ sudo chmod 750 /opt/votingapp/worker
```

| Permission | Identity      | Access               |
| ---------- | ------------- | -------------------- |
| 7 (rwx)    | root          | Read, Write, Execute |
| 5 (r-x)    | voting-worker | Read, Execute        |
| 0 (---)    | Others        | No access            |

#### Source Code Transfer

```console
ubuntu@ip-10-40-11-132:~$ exit
logout
Connection to 10.40.11.132 closed.
```

```console
dev-delorian@devlab:~/Projects/ironhack-project-1$ scp -F ssh_config -r worker votingapp-worker:/home/ubuntu/
.dockerignore                                                                              100%   90     0.4KB/s   00:00    
Dockerfile                                                                                 100%  705     4.5KB/s   00:00    
Program.cs                                                                                 100%   12KB  73.7KB/s   00:00    
Worker.csproj                                                                              100%  468     3.7KB/s   00:00 
```

| Parameter        | Description                   |
| ---------------- | ----------------------------- |
| -F ssh_config    | Use project SSH configuration |
| -r               | Copy directories recursively  |
| worker           | Local source directory        |
| votingapp-worker | Destination SSH host alias    |
| /home/ubuntu/    | Remote destination directory  |

| Directory             | Purpose               | Owner  |
| --------------------- | --------------------- | ------ |
| /home/ubuntu/worker   | Source code and build | ubuntu |
| /opt/votingapp/worker | Published application | root   |

#### Build and Publish

```console
$ ssh -F ssh_config votingapp-worker
...
ubuntu@ip-10-40-11-132:~$ cd ~/worker
```

| Command        | Purpose                            |
| -------------- | ---------------------------------- |
| dotnet restore | Download dependencies              |
| dotnet build   | Compile the application            |
| dotnet publish | Prepare application for deployment |
| dotnet run     | Build and run from source          |
| dotnet App.dll | Run a compiled application         |

Restore Dependencies:

```console
ubuntu@ip-10-40-11-132:~/worker$ dotnet restore

Welcome to .NET 10.0!
---------------------
SDK Version: 10.0.116

----------------
Installed an ASP.NET Core HTTPS development certificate.
To trust the certificate, run 'dotnet dev-certs https --trust'
Learn about HTTPS: https://aka.ms/dotnet-https

----------------
Write your first app: https://aka.ms/dotnet-hello-world
Find out what's new: https://aka.ms/dotnet-whats-new
Explore documentation: https://aka.ms/dotnet-docs
Report issues and find source on GitHub: https://github.com/dotnet/core
Use 'dotnet --help' to see available commands or visit: https://aka.ms/dotnet-cli
--------------------------------------------------------------------------------------
Restore complete (2.7s)

Build succeeded in 3.2s
```

| Package             | Purpose                 |
| ------------------- | ----------------------- |
| Newtonsoft.Json     | JSON serialization      |
| Npgsql              | PostgreSQL connectivity |
| StackExchange.Redis | Redis connectivity      |

Build and Publish:

```console
ubuntu@ip-10-40-11-132:~/worker$ dotnet publish -c Release -o ./publish --no-restore
  Worker net10.0 succeeded with 1 warning(s) (5.5s) → publish/
    /home/ubuntu/worker/Program.cs(127,63): warning CS8602: Dereference of a possibly null reference.

Build succeeded with 1 warning(s) in 6.3s
```

| Parameter    | Description                     |
| ------------ | ------------------------------- |
| -c Release   | Use Release build configuration |
| -o ./publish | Specify the output directory    |
| --no-restore | Skip dependency restoration     |

Deploy Published Application:

```console
ubuntu@ip-10-40-11-132:~/worker$ sudo cp -a ./publish/. /opt/votingapp/worker/
ubuntu@ip-10-40-11-132:~/worker$ sudo chown -R root:voting-worker /opt/votingapp/worker
ubuntu@ip-10-40-11-132:~/worker$ sudo chmod -R u=rwX,g=rX,o= /opt/votingapp/worker
```

#### Environment Configuration

| Variable    | Value        | Purpose              |
| ----------- | ------------ | -------------------- |
| DB_HOST     | 10.40.21.125 | PostgreSQL server    |
| DB_USERNAME | postgres     | PostgreSQL user      |
| DB_PASSWORD | <password>   | PostgreSQL password  |
| DB_NAME     | postgres     | PostgreSQL database  |
| REDIS_HOST  | 10.40.21.125 | Redis server         |
| VOTING_MODE | every-click  | Vote processing mode |

| Mode          | Behavior                          |
| ------------- | --------------------------------- |
| every-click   | Every submitted vote is counted   |
| one-per-voter | One vote per voter ID is retained |

create Configuration Directory:

```console
ubuntu@ip-10-40-11-132:~/worker$ sudo mkdir -p /etc/votingapp
ubuntu@ip-10-40-11-132:~/worker$ sudo chmod 750 /etc/votingapp
```

Create Environment File:

```console
$ read -rsp "PostgreSQL password: " DB_PASSWORD
echo
PostgreSQL password:

$ sudo bash -c 'umask 077; cat > /etc/votingapp/worker.env' <<EOF
DB_HOST=10.40.21.125
DB_USERNAME=postgres
DB_PASSWORD=${DB_PASSWORD}
DB_NAME=postgres
REDIS_HOST=10.40.21.125
VOTING_MODE=every-click
EOF

$ unset DB_PASSWORD
```

| Component    | Description                                  |
| ------------ | -------------------------------------------- |
| read -r      | Read input without interpreting backslashes  |
| read -s      | Read input silently without displaying it    |
| read -p      | Display a prompt before reading input        |
| echo         | Print a newline after password input         |
| sudo bash -c | Execute a shell command as root              |
| umask 077    | Restrict permissions for newly created files |
| cat >        | Write input to the destination file          |
| <<EOF        | Heredoc with shell variable expansion        |
| unset        | Remove a variable from the current shell     |

#### systemd Service

```console
ubuntu@ip-10-40-11-132:~/worker$ sudo tee /etc/systemd/system/worker.service > /dev/null <<'EOF'
[Unit]
Description=Voting Application Worker
Wants=network-online.target
After=network-online.target

[Service]
Type=simple
User=voting-worker
Group=voting-worker
WorkingDirectory=/opt/votingapp/worker
EnvironmentFile=/etc/votingapp/worker.env
ExecStart=/usr/bin/dotnet /opt/votingapp/worker/Worker.dll
Restart=on-failure
RestartSec=5s

[Install]
WantedBy=multi-user.target
EOF
```

`[Unit]` = Service Metadata and Dependencies

| Directive   | Description                              |
| ----------- | ---------------------------------------- |
| Description | Human-readable service description       |
| Wants       | Request network-online.target activation |
| After       | Define service startup ordering          |

`[Service]` = Process Configuration

| Directive        | Description                         |
| ---------------- | ----------------------------------- |
| Type=simple      | Run the application in foreground   |
| User             | Dedicated system user               |
| Group            | Dedicated system group              |
| WorkingDirectory | Application working directory       |
| EnvironmentFile  | Load application configuration      |
| ExecStart        | Command used to start the service   |
| Restart          | Automatic restart policy            |
| RestartSec       | Delay before restarting the service |

`[Install]` = Automatic Startup

| Directive                  | Description                       |
| -------------------------- | --------------------------------- |
| WantedBy=multi-user.target | Enable startup in multi-user mode |

Enable and Start Service:

```console
ubuntu@ip-10-40-11-132:~/worker$ sudo systemctl daemon-reload
ubuntu@ip-10-40-11-132:~/worker$ sudo systemctl enable --now worker.service
Created symlink /etc/systemd/system/multi-user.target.wants/worker.service → /etc/systemd/system/worker.service.
```

#### Service Health Verification

Check status:

```console
ubuntu@ip-10-40-11-132:~/worker$ systemctl status worker.service --no-pager
● worker.service - Voting Application Worker
     Loaded: loaded (/etc/systemd/system/worker.service; enabled; preset: enabled)
     Active: active (running) since Tue 2026-12-15 11:50:49 UTC; 55s ago
   Main PID: 4107 (dotnet)
      Tasks: 15 (limit: 3748)
     Memory: 28.3M (peak: 28.4M)
        CPU: 2.302s
     CGroup: /system.slice/worker.service
             └─4107 /usr/bin/dotnet /opt/votingapp/worker/Worker.dll

Dec 15 11:50:49 ip-10-40-11-132 systemd[1]: Started worker.service - Voting Application Worker.
Dec 15 11:50:49 ip-10-40-11-132 dotnet[4107]: Connecting to db: host=10.40.21.125 user=postgres database=postgres
Dec 15 11:50:49 ip-10-40-11-132 dotnet[4107]: Found redis at 10.40.21.125
Dec 15 11:50:49 ip-10-40-11-132 dotnet[4107]: Connecting to redis
Dec 15 11:50:50 ip-10-40-11-132 dotnet[4107]: Connected to db
```

Check Application Logs:

```console
ubuntu@ip-10-40-11-132:~/worker$ sudo journalctl -u worker.service -n 30 --no-pager
Dec 15 11:50:49 ip-10-40-11-132 systemd[1]: Started worker.service - Voting Application Worker.
Dec 15 11:50:49 ip-10-40-11-132 dotnet[4107]: Connecting to db: host=10.40.21.125 user=postgres database=postgres
Dec 15 11:50:49 ip-10-40-11-132 dotnet[4107]: Found redis at 10.40.21.125
Dec 15 11:50:49 ip-10-40-11-132 dotnet[4107]: Connecting to redis
Dec 15 11:50:50 ip-10-40-11-132 dotnet[4107]: Connected to db
```

| Parameter  | Description                         |
| ---------- | ----------------------------------- |
| -u         | Filter logs by systemd unit         |
| -n 30      | Display the last 30 log entries     |
| --no-pager | Display output directly in terminal |

```console
$ ubuntu@ip-10-40-11-132:~/worker$ exit
logout
Connection to 10.40.11.132 closed.
```

### 5.2: Vote Application

#### Python Environment Installation

```console
$ ssh -F ssh_config votingapp-web
```

```console
ubuntu@ip-10-40-1-124:~$ sudo apt install -y python3 python3-venv python3-pip
```

| Package      | Purpose                             |
| ------------ | ----------------------------------- |
| python3      | Python interpreter                  |
| python3-venv | Create isolated Python environments |
| python3-pip  | Install Python packages             |

```console
ubuntu@ip-10-40-1-124:~$ python3 --version
Python 3.12.3
```

#### Dedicated System User

Create System User:

```console
ubuntu@ip-10-40-1-124:~$ sudo useradd \
    --system \
    --user-group \
    --home-dir /var/lib/voting-vote \
    --create-home \
    --shell /usr/sbin/nologin \
    voting-vote
```

Gunicorn 26 needs a home directory.

Create Application Directory:

```console
ubuntu@ip-10-40-1-124:~$ sudo mkdir -p /opt/votingapp/vote
ubuntu@ip-10-40-1-124:~$ sudo chown root:voting-vote /opt/votingapp/vote
ubuntu@ip-10-40-1-124:~$ sudo chmod 750 /opt/votingapp/vote
```

| Directory            | Owner       | Group       | Purpose                 |
| -------------------- | ----------- | ----------- | ----------------------- |
| /var/lib/voting-vote | voting-vote | voting-vote | Writable home directory |
| /opt/votingapp/vote  | root        | voting-vote | Application and venv    |

```console
ubuntu@ip-10-40-1-124:~$ exit
logout
Connection to 98.80.198.126 closed.
```

#### Source Code Transfer

Transfer Source Code:

```console
$ scp -F ssh_config -r vote votingapp-web:/home/ubuntu/
requirements.txt                                                                                                              100%   43     0.3KB/s   00:00    
app.py                                                                                                                        100% 2060    14.2KB/s   00:00    
Dockerfile                                                                                                                    100% 1307    10.3KB/s   00:00    
index.html                                                                                                                    100% 2010    11.2KB/s   00:00    
style.css                                                                                                                     100% 1906    13.0KB/s   00:00    
```

#### Deploy Source Code

Connect to Web Server

```console
$ ssh -F ssh_config votingapp-web
```

Deploy Source Code:

```console
ubuntu@ip-10-40-1-124:~$ sudo cp -a ~/vote/. /opt/votingapp/vote/
ubuntu@ip-10-40-1-124:~$ sudo chown -R root:voting-vote /opt/votingapp/vote
ubuntu@ip-10-40-1-124:~$ sudo chmod -R u=rwX,g=rX,o= /opt/votingapp/vote
```

| Directory            | Owner       | Purpose                 |
| -------------------- | ----------- | ----------------------- |
| /home/ubuntu/vote    | ubuntu      | Transferred source code |
| /opt/votingapp/vote  | root        | Deployed application    |
| /var/lib/voting-vote | voting-vote | Writable home directory |

#### Virtual Environment and Dependencies

Create Virtual Environment:

```console
ubuntu@ip-10-40-1-124:~$ sudo python3 -m venv /opt/votingapp/vote/.venv
```

Upgrade pip inside Virtual Environment

```console
ubuntu@ip-10-40-1-124:~$ sudo /opt/votingapp/vote/.venv/bin/python -m pip install --upgrade pip
...
Successfully installed pip-26.3.1
```

Install Application Dependencies:

```console
ubuntu@ip-10-40-1-124:~$ sudo /opt/votingapp/vote/.venv/bin/python -m pip install \
    -r /opt/votingapp/vote/requirements.txt
...
Successfully installed Flask-3.1.3 Redis-8.1.0 blinker-1.9.0 click-8.5.1 gunicorn-26.2.0 itsdangerous-2.2.0 jinja2-3.1.6 markupsafe-3.0.4 werkzeug-3.1.9
```

Verify Dependencies:

```console
ubuntu@ip-10-40-1-124:~$ sudo -u voting-vote /opt/votingapp/vote/.venv/bin/python -m pip check
No broken requirements found.
```

#### Environment Configuration

| Variable    | Value        | Purpose              |
| ----------- | ------------ | -------------------- |
| REDIS_HOST  | 10.40.21.125 | Redis server address |
| REDIS_PORT  | 6379         | Redis listening port |
| OPTION_A    | Cats         | First voting option  |
| OPTION_B    | Dogs         | Second voting option |
| VOTING_MODE | every-click  | Vote processing mode |

| Mode          | Behavior                          |
| ------------- | --------------------------------- |
| every-click   | Every submitted vote is counted   |
| one-per-voter | One vote per voter ID is retained |

Create Configuration Directory:

```console
ubuntu@ip-10-40-1-124:~$ sudo mkdir -p /etc/votingapp
ubuntu@ip-10-40-1-124:~$ sudo chmod 750 /etc/votingapp
```

Create Environment File:

```console
ubuntu@ip-10-40-1-124:~$ sudo bash -c 'umask 077; cat > /etc/votingapp/vote.env' <<'EOF'
REDIS_HOST=10.40.21.125
REDIS_PORT=6379
OPTION_A=Cats
OPTION_B=Dogs
VOTING_MODE=every-click
EOF
```

| Object    | Default Mode | umask | Result |
| --------- | ------------ | ----- | ------ |
| File      | 666          | 077   | 600    |
| Directory | 777          | 077   | 700    |

```
0666 & ~0077 = 0600
```

| Command   | Purpose                                     |
| --------- | ------------------------------------------- |
| chmod 600 | Set permissions on an existing file         |
| umask 077 | Restrict permissions on newly created files |

#### systemd Service and Linux Capabilities

```console
ubuntu@ip-10-40-1-124:~$ sudo tee /etc/systemd/system/vote.service > /dev/null <<'EOF'
[Unit]
Description=Voting Application Vote
Wants=network-online.target
After=network-online.target

[Service]
Type=simple
User=voting-vote
Group=voting-vote
WorkingDirectory=/opt/votingapp/vote
EnvironmentFile=/etc/votingapp/vote.env
ExecStart=/opt/votingapp/vote/.venv/bin/gunicorn app:app --bind 0.0.0.0:80 --workers 4 --log-file - --access-logfile - --keep-alive 0
AmbientCapabilities=CAP_NET_BIND_SERVICE
CapabilityBoundingSet=CAP_NET_BIND_SERVICE
NoNewPrivileges=true
Restart=on-failure
RestartSec=5s

[Install]
WantedBy=multi-user.target
EOF
```

| Parameter          | Description                    |
| ------------------ | ------------------------------ |
| app:app            | Flask application in app.py    |
| --bind 0.0.0.0:80  | Listen on all IPv4 interfaces  |
| --workers 4        | Start four worker processes    |
| --log-file -       | Write error logs to stderr     |
| --access-logfile - | Write access logs to stdout    |
| --keep-alive 0     | Set keep-alive timeout to zero |

| Directive             | Description                           |
|-----------------------|---------------------------------------|
| AmbientCapabilities   | Grant the specified capability        |
| CapabilityBoundingSet | Limit available capabilities          |
| NoNewPrivileges       | Prevent gaining additional privileges |

Enable and Start Service:

```console
ubuntu@ip-10-40-1-124:~$ sudo systemctl daemon-reload
ubuntu@ip-10-40-1-124:~$ sudo systemctl enable --now vote.service
Created symlink /etc/systemd/system/multi-user.target.wants/vote.service → /etc/systemd/system/vote.service.
```

#### Service Health Verification

Verify Service Status:

```console
ubuntu@ip-10-40-1-124:~$ systemctl status vote.service --no-pager
● vote.service - Voting Application Vote
     Loaded: loaded (/etc/systemd/system/vote.service; enabled; preset: enabled)
     Active: active (running) since Tue 2026-12-15 14:54:33 UTC; 45min ago
   Main PID: 6131 (gunicorn)
      Tasks: 6 (limit: 1753)
     Memory: 101.3M (peak: 101.5M)
        CPU: 1.921s
     CGroup: /system.slice/vote.service
             ├─6131 /opt/votingapp/vote/.venv/bin/python /opt/votingapp/vote/.venv/bin/gunicorn app:app --bind 0.0.0.0:80 --workers 4 --log-file - --access-logfile - --keep-alive 0
             ├─6132 /opt/votingapp/vote/.venv/bin/python /opt/votingapp/vote/.venv/bin/gunicorn app:app --bind 0.0.0.0:80 --workers 4 --log-file - --access-logfile - --keep-alive 0
             ├─6133 /opt/votingapp/vote/.venv/bin/python /opt/votingapp/vote/.venv/bin/gunicorn app:app --bind 0.0.0.0:80 --workers 4 --log-file - --access-logfile - --keep-alive 0
             ├─6134 /opt/votingapp/vote/.venv/bin/python /opt/votingapp/vote/.venv/bin/gunicorn app:app --bind 0.0.0.0:80 --workers 4 --log-file - --access-logfile - --keep-alive 0
             └─6135 /opt/votingapp/vote/.venv/bin/python /opt/votingapp/vote/.venv/bin/gunicorn app:app --bind 0.0.0.0:80 --workers 4 --log-file - --access-logfile - --keep-alive 0

Dec 15 14:54:33 ip-10-40-1-124 systemd[1]: Started vote.service - Voting Application Vote.
Dec 15 14:54:33 ip-10-40-1-124 gunicorn[6131]: [2026-12-15 14:54:33 +0000] [6131] [INFO] Starting gunicorn 26.2.0
Dec 15 14:54:33 ip-10-40-1-124 gunicorn[6131]: [2026-12-15 14:54:33 +0000] [6131] [INFO] Listening at: http://0.0.0.0:80 (6131)
Dec 15 14:54:33 ip-10-40-1-124 gunicorn[6131]: [2026-12-15 14:54:33 +0000] [6131] [INFO] Using worker: sync
Dec 15 14:54:33 ip-10-40-1-124 gunicorn[6132]: [2026-12-15 14:54:33 +0000] [6132] [INFO] Booting worker with pid: 6132
Dec 15 14:54:33 ip-10-40-1-124 gunicorn[6133]: [2026-12-15 14:54:33 +0000] [6133] [INFO] Booting worker with pid: 6133
Dec 15 14:54:33 ip-10-40-1-124 gunicorn[6134]: [2026-12-15 14:54:33 +0000] [6134] [INFO] Booting worker with pid: 6134
Dec 15 14:54:33 ip-10-40-1-124 gunicorn[6135]: [2026-12-15 14:54:33 +0000] [6135] [INFO] Booting worker with pid: 6135
Dec 15 14:54:33 ip-10-40-1-124 gunicorn[6131]: [2026-12-15 14:54:33 +0000] [6131] [INFO] Control socket listening at /var/lib/voting-vote/.gunicorn/gunicorn.ctl
Dec 15 15:25:56 ip-10-40-1-124 gunicorn[6135]: 45.140.222.140 - - [15/Dec/2026:15:25:56 +0000] "GET / HTTP/1.1" 200 1395 "-" "Mozilla/5.0 (compatible; CriminalIP/1.0; …minalip.io/)"
Hint: Some lines were ellipsized, use -l to show in full.
```

Verify Application Logs:

```console
ubuntu@ip-10-40-1-124:~$ sudo journalctl -u vote.service -n 30 --no-pager
Dec 15 14:54:33 ip-10-40-1-124 systemd[1]: Started vote.service - Voting Application Vote.
Dec 15 14:54:33 ip-10-40-1-124 gunicorn[6131]: [2026-12-15 14:54:33 +0000] [6131] [INFO] Starting gunicorn 26.2.0
Dec 15 14:54:33 ip-10-40-1-124 gunicorn[6131]: [2026-12-15 14:54:33 +0000] [6131] [INFO] Listening at: http://0.0.0.0:80 (6131)
Dec 15 14:54:33 ip-10-40-1-124 gunicorn[6131]: [2026-12-15 14:54:33 +0000] [6131] [INFO] Using worker: sync
Dec 15 14:54:33 ip-10-40-1-124 gunicorn[6132]: [2026-12-15 14:54:33 +0000] [6132] [INFO] Booting worker with pid: 6132
Dec 15 14:54:33 ip-10-40-1-124 gunicorn[6133]: [2026-12-15 14:54:33 +0000] [6133] [INFO] Booting worker with pid: 6133
Dec 15 14:54:33 ip-10-40-1-124 gunicorn[6134]: [2026-12-15 14:54:33 +0000] [6134] [INFO] Booting worker with pid: 6134
Dec 15 14:54:33 ip-10-40-1-124 gunicorn[6135]: [2026-12-15 14:54:33 +0000] [6135] [INFO] Booting worker with pid: 6135
Dec 15 14:54:33 ip-10-40-1-124 gunicorn[6131]: [2026-12-15 14:54:33 +0000] [6131] [INFO] Control socket listening at /var/lib/voting-vote/.gunicorn/gunicorn.ctl
Dec 15 15:25:56 ip-10-40-1-124 gunicorn[6135]: 45.140.222.140 - - [15/Dec/2026:15:25:56 +0000] "GET / HTTP/1.1" 200 1395 "-" "Mozilla/5.0 (compatible; CriminalIP/1.0; +https://security.criminalip.io/)"
Dec 15 15:41:12 ip-10-40-1-124 gunicorn[6133]: 201.159.94.2 - - [15/Dec/2026:15:41:12 +0000] "POST / HTTP/1.0" 400 167 "-" "-"
Dec 15 15:41:12 ip-10-40-1-124 gunicorn[6135]: 201.159.94.2 - - [15/Dec/2026:15:41:12 +0000] "GET /nms_probe_852520.aspx HTTP/1.1" 404 207 "-" "-"
```

Verify Non-root Execution:

```console
ubuntu@ip-10-40-1-124:~$ ps -eo user:20,group:20,pid,comm | grep gunicorn
voting-vote          voting-vote             6131 gunicorn
voting-vote          voting-vote             6132 gunicorn
voting-vote          voting-vote             6133 gunicorn
voting-vote          voting-vote             6134 gunicorn
voting-vote          voting-vote             6135 gunicorn
```

Verify HTTP Endpoint:

```console
ubuntu@ip-10-40-1-124:~$ curl -fsS -o /dev/null -w 'HTTP Status: %{http_code}\n' \
    http://127.0.0.1/
HTTP Status: 200
```

| Parameter    | Description                         |
|--------------|-------------------------------------|
| -f           | Fail on HTTP errors                 |
| -s           | Disable progress output             |
| -S           | Display errors in silent mode       |
| -o /dev/null | Discard the response body           |
| -w           | Display formatted response metadata |
| %{http_code} | HTTP response status code           |

127.0.0.1 -> Loopback Address (localhost)

Verify Public Access on Local VM, Terminal B:

```console
$ terraform -chdir=terraform output -raw vote_url
echo
http://98.80.198.126
```

Open the Web Page in Browser: http://98.80.198.126

Close the SSH connection with the Web Server:

Terminal A

```close
ubuntu@ip-10-40-1-124:~$ exit
logout
Connection to 98.80.198.126 closed.
```

### 5.3: Result Application

#### Installing Node.js 24 LTS

Connect the Web Server via SSH:

```console
$ ssh -F ssh_config votingapp-web
```

Install Node.js 24 LTS from NodeSource 
because the standard Ubuntu 24.04's repository contains a older version:

```console
ubuntu@ip-10-40-1-124:~$ curl -fsSL https://deb.nodesource.com/setup_24.x -o /tmp/nodesource_setup.sh
ubuntu@ip-10-40-1-124:~$ sudo bash /tmp/nodesource_setup.sh
ubuntu@ip-10-40-1-124:~$ sudo apt install -y nodejs
ubuntu@ip-10-40-1-124:~$ rm /tmp/nodesource_setup.sh
```

Check:

```console
ubuntu@ip-10-40-1-124:~$ node --version
npm --version
v24.24.0
11.21.3
```

#### Dedicated System User

```console
ubuntu@ip-10-40-1-124:~$ sudo useradd \
    --system \
    --user-group \
    --home-dir /opt/votingapp/result \
    --no-create-home \
    --shell /usr/sbin/nologin \
    voting-result
```

```console
ubuntu@ip-10-40-1-124:~$ sudo mkdir -p /opt/votingapp/result
sudo chown root:voting-result /opt/votingapp/result
sudo chmod 750 /opt/votingapp/result
```

#### Source Code Transfer

On Local VM, Terminal B:

```console
$ scp -F ssh_config -r result votingapp-web:/home/ubuntu/
package-lock.json                                                                                                                                  100%   76KB 145.3KB/s   00:00    
.dockerignore                                                                                                                                      100%   14     0.1KB/s   00:00    
Dockerfile                                                                                                                                         100%  728     5.6KB/s   00:00    
package.json                                                                                                                                       100%  331     2.5KB/s   00:00    
server.js                                                                                                                                          100% 3417    23.7KB/s   00:00    
angular.min.js                                                                                                                                     100%  148KB 258.3KB/s   00:00    
app.js                                                                                                                                             100% 1536    11.4KB/s   00:00    
index.html                                                                                                                                         100% 1406     9.4KB/s   00:00    
style.css                                                                                                                                          100% 1751     6.8KB/s   00:00    
socket.io.js                                                                                                                                       100%   49KB 140.5KB/s   00:00  
```

#### Dependencies Installation

On the Web Server, Terminal A:

```console
ubuntu@ip-10-40-1-124:~$ sudo cp -a ~/result/. /opt/votingapp/result/
ubuntu@ip-10-40-1-124:~$ sudo npm --prefix /opt/votingapp/result ci --omit=dev
```

```console
ubuntu@ip-10-40-1-124:~$ sudo chown -R root:voting-result /opt/votingapp/result
sudo chmod -R u=rwX,g=rX,o= /opt/votingapp/result
```

#### Environment Configuration

```console
ubuntu@ip-10-40-1-124:~$ read -rsp "PostgreSQL password: " DB_PASSWORD
echo
PostgreSQL password: 
ubuntu@ip-10-40-1-124:~$ sudo bash -c 'umask 077; cat > /etc/votingapp/result.env' <<EOF
PORT=8080
PG_HOST=10.40.21.125
PG_PORT=5432
PG_USER=postgres
PG_PASSWORD=${DB_PASSWORD}
PG_DATABASE=postgres
EOF
ubuntu@ip-10-40-1-124:~$ unset DB_PASSWORD
ubuntu@ip-10-40-1-124:~$ sudo chmod 600 /etc/votingapp/result.env
```

#### systemd Service

```console
ubuntu@ip-10-40-1-124:~$ sudo tee /etc/systemd/system/result.service > /dev/null <<'EOF'
[Unit]
Description=Voting Application Result
Wants=network-online.target
After=network-online.target

[Service]
Type=simple
User=voting-result
Group=voting-result
WorkingDirectory=/opt/votingapp/result
EnvironmentFile=/etc/votingapp/result.env
ExecStart=/usr/bin/node /opt/votingapp/result/server.js
Restart=on-failure
RestartSec=5s

[Install]
WantedBy=multi-user.target
EOF
```

```console
ubuntu@ip-10-40-1-124:~$ sudo systemctl daemon-reload
ubuntu@ip-10-40-1-124:~$ sudo systemctl enable --now result.service
Created symlink /etc/systemd/system/multi-user.target.wants/result.service → /etc/systemd/system/result.service.
```

#### Service Health Verification

```console
ubuntu@ip-10-40-1-124:~$ systemctl status result.service --no-pager
● result.service - Voting Application Result
     Loaded: loaded (/etc/systemd/system/result.service; enabled; preset: enabled)
     Active: active (running) since Tue 2026-12-15 16:52:40 UTC; 4min 25s ago
   Main PID: 7718 (MainThread)
      Tasks: 11 (limit: 1753)
     Memory: 22.4M (peak: 27.0M)
        CPU: 632ms
     CGroup: /system.slice/result.service
             └─7718 /usr/bin/node /opt/votingapp/result/server.js

Dec 15 16:52:40 ip-10-40-1-124 systemd[1]: Started result.service - Voting Application Result.
Dec 15 16:52:41 ip-10-40-1-124 node[7718]: Connecting to db: host=10.40.21.125 port=5432 user=postgres database=postgres
Dec 15 16:52:41 ip-10-40-1-124 node[7718]: App running on port 8080
Dec 15 16:52:41 ip-10-40-1-124 node[7718]: Connected to db
```

```console
ubuntu@ip-10-40-1-124:~$ sudo journalctl -u result.service -n 20 --no-pager
Dec 15 16:52:40 ip-10-40-1-124 systemd[1]: Started result.service - Voting Application Result.
Dec 15 16:52:41 ip-10-40-1-124 node[7718]: Connecting to db: host=10.40.21.125 port=5432 user=postgres database=postgres
Dec 15 16:52:41 ip-10-40-1-124 node[7718]: App running on port 8080
Dec 15 16:52:41 ip-10-40-1-124 node[7718]: Connected to db
```

Open in Browser: http://98.80.198.126:8080

### 5.4: End-to-End Testing

Open in Browser: http://98.80.198.126

Vote for Cat and once for Dog. 

Refresh, vote again.

Open in Browser: http://98.80.198.126:8080

Check the results.

### 5.5: Reboot and Recovery Testing

Reboot All Servers on Local VM, Terminal B:

```console
$ ssh -F ssh_config votingapp-data 'sudo reboot'
$ ssh -F ssh_config votingapp-worker 'sudo reboot'
$ ssh -F ssh_config votingapp-web 'sudo reboot'
```

### Automatic Service Recovery

```console
$ ssh -F ssh_config votingapp-data \
    'systemctl is-active postgresql@16-main redis-server'
active
active
```

```console
$ ssh -F ssh_config votingapp-worker \
    'systemctl is-active worker.service'
active
```

```console
$ ssh -F ssh_config votingapp-web \
    'systemctl is-active vote.service result.service'
active
active
```

#### Data Persistence and End-to-End Verification

Check the previous votes: http://98.80.198.126:8080

Open in Browser: http://98.80.198.126

Vote for Cat.

Check again: http://98.80.198.126:8080

| Verification                | Expected Result |
|-----------------------------|-----------------|
| PostgreSQL automatic startup| Active          |
| Redis automatic startup     | Active          |
| Worker automatic startup    | Active          |
| Vote automatic startup      | Active          |
| Result automatic startup    | Active          |
| Previous votes preserved    | Yes             |
| New votes processed         | Yes             |

#### Save systemd Unit Files

##### Web-server: Vote & Result

On Local VM:

```console
$ $ scp -F ssh_config \
    votingapp-web:/etc/systemd/system/vote.service \
    systemd/
vote.service                                                                                                                                                           100%  544     2.0KB/s   00:00    
```

```console
$ scp -F ssh_config \
    votingapp-web:/etc/systemd/system/result.service \
    systemd/
result.service                                                                                                                                                         100%  371     1.1KB/s   00:00 
```

##### Worker-server: Worker

```console
$ scp -F ssh_config \
    votingapp-worker:/etc/systemd/system/worker.service \
    systemd/
worker.service                                                                                                                                                         100%  374     0.9KB/s   00:00
```

##### Data-server: PostgreSQL & Redis

Create a directory for Drop-in Configuration:

```console
$ mkdir -p \
    systemd/postgresql@16-main.service.d \
    systemd/redis-server.service.d
```

Copy configurations:

```console
$ scp -F ssh_config \
    votingapp-data:/etc/systemd/system/postgresql@16-main.service.d/override.conf \
    systemd/postgresql@16-main.service.d/
override.conf                                                                                                                                                          100%   43     0.1KB/s   00:00 
```

```console
$ scp -F ssh_config \
    votingapp-data:/etc/systemd/system/redis-server.service.d/override.conf \
    systemd/redis-server.service.d/
override.conf                                                                                                                                                          100%   43     0.1KB/s   00:00 
```

##### Verify Directory Structure

```console
$ find systemd/ -type f | sort
systemd/postgresql@16-main.service.d/override.conf
systemd/README.md
systemd/redis-server.service.d/override.conf
systemd/result.service
systemd/vote.service
systemd/worker.service
```
## Destroy & Teardown

### Terraform Destroy

```console
$ terraform -chdir=terraform destroy
...
Destroy complete! Resources: 33 destroyed.
```

### Local Cleanup

```console
$ rm -f terraform/tfplan ssh_config .known_hosts
```

### Teardown Verification

```console
$ ./verify-teardown.sh
Checking account 686699774218, region us-east-1
Your handle: dev-delorian
PASS  no running or stopped EC2 instance tagged Project=votingapp and student=dev-delorian
PASS  no NAT Gateway left (they bill every hour)
PASS  no Elastic IP tagged Project=votingapp
PASS  no VPC tagged Project=votingapp
PASS  no Route 53 private zone of yours (Project=votingapp, student=dev-delorian) left
PASS  no DHCP options set tagged Project=votingapp
PASS  no key pair tagged Project=votingapp and student=dev-delorian
PASS  no EBS volume tagged Project=votingapp and student=dev-delorian
FAIL  nothing else tagged Project=votingapp and student=dev-delorian is left (any type, any service)
PASS  no private key (*.pem) or .secrets/ folder left in this repository

NOT CLEAN: 1 leftover(s). Remove them and run this again.
```

# Day 3


## Phase 6: Deployment Automation

### 6.1: Infrastructure Provisioning Automation

Auomate the Terraform infrastructure creation: `provision.sh`.

Validate its syntax:

```console
$ bash -n provision.sh
```

Make it executable:

```console
$ chmod +x provision.sh
```

Automate teardown: `teardown.sh`.

Make it executable:

```console
$ chmod +x teardown.sh
```

### 6.2: Deployment Automation

Automate deployment: `deploy.sh`.

Validate its syntax:

```console
$ bash -n ~/Projects/ironhack-project-1/deploy.sh
```

Make it executable:

```console
$ chmod +x ~/Projects/ironhack-project-1/deploy.sh
```

# Day 4

## Phase 7: Documentation & Presentation

### 7.1: Final Project README

















