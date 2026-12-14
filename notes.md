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

| Type     | Meaning                                          |
|----------|--------------------------------------------------|
| feat     | Introduce new functionality                      |
| fix      | Fix a bug                                        |
| docs     | Update documentation                             |
| refactor | Restructure code without changing functionality  |
| chore    | Perform maintenance or housekeeping tasks        |
| test     | Add or update tests                              |
| style    | Change code formatting without changing logic    |
| perf     | Improve performance                              |
| ci       | Change CI/CD configuration                       |
| build    | Change build system or dependencies              |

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

| Parameter             | Description                                      |
|-----------------------|--------------------------------------------------|
| BlockPublicAcls       | Blocks new public ACLs                           |
| IgnorePublicAcls      | Ignores public permissions in existing ACLs      |
| BlockPublicPolicy     | Blocks new public bucket policies                |
| RestrictPublicBuckets | Restricts access when a public policy exists     |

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
|-----------------------|----------|---------|--------|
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

| Variable             | Type   | Default Value  |
|----------------------|--------|----------------|
| region               | string | us-east-1      |
| vpc_cidr             | string | 10.40.0.0/16   |
| public_subnet_cidr   | string | 10.40.1.0/24   |
| worker_subnet_cidr   | string | 10.40.11.0/24  |
| data_subnet_cidr     | string | 10.40.21.0/24  |
| web_instance_type    | string | t3.small       |
| worker_instance_type | string | t3.medium      |
| data_instance_type   | string | t3.micro       |
| root_volume_size     | number | 20             |
| admin_cidr           | string | No default     |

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

| File               | Purpose                         |
|--------------------|---------------------------------|
| providers.tf       | Provider and backend settings   |
| backend.tfbackend  | S3 backend connection settings  |
| variables.tf       | Input variable declarations     |
| terraform.tfvars   | Input variable values           |

### 2.4: Terraform SSH Key Pair

#### Architecture & Parameters

| Parameter          | Value                     |
|--------------------|---------------------------|
| Key Algorithm      | ED25519                   |
| Key Size           | 256 bits (public key)     |
| AWS Key Pair Name  | votingapp-dev-delorian    |
| Local Private Key  | votingapp.pem             |
| File Permissions   | 0600                      |
| Managed by         | Terraform                 |
| Used by            | Web, Worker, Data Servers |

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

| Component    | Meaning                     |
|--------------|-----------------------------|
| aws_key_pair | Resource type               |
| ssh          | Local resource name         |

Local Sensitive File

| Component          | Meaning                  |
|--------------------|--------------------------|
| tls_private_key    | Resource type            |
| ssh                | Local resource name      |
| public_key_openssh | Computed attribute       |

### 2.5: VPC & Subnets

| Resource       | CIDR Block    | Auto-assign Public IPv4 |
|----------------|---------------|-------------------------|
| VPC            | 10.40.0.0/16  | N/A                     |
| Public Subnet  | 10.40.1.0/24  | Yes                     |
| Worker Subnet  | 10.40.11.0/24 | No                      |
| Data Subnet    | 10.40.21.0/24 | No                      |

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
|--------------|------------------|------------|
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
|--------------|------------------|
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
|----------------|---------------------|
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

| Parameter         | Purpose                       |
|-------------------|-------------------------------|
| security_group_id | Security Group to modify      |
| description       | Description of the rule       |
| cidr_ipv4         | Allowed source IPv4 range     |
| ip_protocol       | Network protocol              |
| from_port         | Start of the port range       |
| to_port           | End of the port range         |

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
|-------------|-------------|------|--------------------|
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

| Parameter       | Web Server   | Worker Server | Data Server |
|-----------------|--------------|---------------|-------------|
| Instance Type   | t3.small     | t3.medium     | t3.micro    |
| vCPU            | 2            | 2             | 2           |
| RAM             | 2 GiB        | 4 GiB         | 1 GiB       |
| OS              | Ubuntu 24.04 | Ubuntu 24.04  | Ubuntu 24.04|
| Architecture    | x86_64       | x86_64        | x86_64      |
| Root Volume     | 20 GiB       | 20 GiB        | 20 GiB      |
| Volume Type     | gp3          | gp3           | gp3         |
| EBS Encryption  | Enabled      | Enabled       | Enabled     |
| Public IP       | Yes          | No            | No          |
| IMDSv2          | Required     | Required      | Required    |
| SSH Key         | Shared       | Shared        | Shared      |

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

| Parameter                   | Purpose                     |
|-----------------------------|-----------------------------|
| ami                         | Operating system image      |
| instance_type               | EC2 hardware configuration  |
| subnet_id                   | Target subnet               |
| vpc_security_group_ids      | Associated security groups  |
| associate_public_ip_address | Assign a public IPv4 address|
| key_name                    | SSH key pair                |
| root_block_device           | Root EBS configuration      |
| metadata_options            | IMDS configuration          |
| volume_tags                 | EBS volume tags             |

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


