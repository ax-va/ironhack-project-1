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
data.external.me: Reading...
data.external.me: Read complete after 1s [id=-]
data.aws_availability_zones.available: Reading...
data.aws_ami.ubuntu: Reading...
data.aws_availability_zones.available: Read complete after 1s [id=us-east-1]
data.aws_ami.ubuntu: Read complete after 1s [id=ami-0a084a1652a5603a3]

Terraform used the selected providers to generate the following execution plan. Resource actions are indicated with the
following symbols:
  + create

Terraform will perform the following actions:

  # aws_eip.nat will be created
  + resource "aws_eip" "nat" {
      + allocation_id        = (known after apply)
      + arn                  = (known after apply)
      + association_id       = (known after apply)
      + carrier_ip           = (known after apply)
      + customer_owned_ip    = (known after apply)
      + domain               = "vpc"
      + id                   = (known after apply)
      + instance             = (known after apply)
      + ipam_pool_id         = (known after apply)
      + network_border_group = (known after apply)
      + network_interface    = (known after apply)
      + private_dns          = (known after apply)
      + private_ip           = (known after apply)
      + ptr_record           = (known after apply)
      + public_dns           = (known after apply)
      + public_ip            = (known after apply)
      + public_ipv4_pool     = (known after apply)
      + region               = "us-east-1"
      + tags                 = {
          + "Name" = "votingapp-nat-eip-dev-delorian"
        }
      + tags_all             = {
          + "Name"    = "votingapp-nat-eip-dev-delorian"
          + "Project" = "votingapp"
          + "student" = "dev-delorian"
        }
    }

  # aws_instance.data will be created
  + resource "aws_instance" "data" {
      + ami                                  = "ami-0a084a1652a5603a3"
      + arn                                  = (known after apply)
      + associate_public_ip_address          = false
      + availability_zone                    = (known after apply)
      + disable_api_stop                     = (known after apply)
      + disable_api_termination              = (known after apply)
      + ebs_optimized                        = (known after apply)
      + enable_primary_ipv6                  = (known after apply)
      + force_destroy                        = false
      + get_password_data                    = false
      + host_id                              = (known after apply)
      + host_resource_group_arn              = (known after apply)
      + iam_instance_profile                 = (known after apply)
      + id                                   = (known after apply)
      + instance_initiated_shutdown_behavior = (known after apply)
      + instance_lifecycle                   = (known after apply)
      + instance_state                       = (known after apply)
      + instance_type                        = "t3.micro"
      + ipv6_address_count                   = (known after apply)
      + ipv6_addresses                       = (known after apply)
      + key_name                             = "votingapp-dev-delorian"
      + monitoring                           = (known after apply)
      + outpost_arn                          = (known after apply)
      + password_data                        = (known after apply)
      + placement_group                      = (known after apply)
      + placement_group_id                   = (known after apply)
      + placement_partition_number           = (known after apply)
      + primary_network_interface_id         = (known after apply)
      + private_dns                          = (known after apply)
      + private_ip                           = (known after apply)
      + public_dns                           = (known after apply)
      + public_ip                            = (known after apply)
      + region                               = "us-east-1"
      + secondary_private_ips                = (known after apply)
      + security_groups                      = (known after apply)
      + source_dest_check                    = true
      + spot_instance_request_id             = (known after apply)
      + subnet_id                            = (known after apply)
      + tags                                 = {
          + "Name" = "data-server"
        }
      + tags_all                             = {
          + "Name"    = "data-server"
          + "Project" = "votingapp"
          + "student" = "dev-delorian"
        }
      + tenancy                              = (known after apply)
      + user_data_base64                     = (known after apply)
      + user_data_replace_on_change          = false
      + volume_tags                          = {
          + "Name" = "votingapp-data-root-dev-delorian"
        }
      + vpc_security_group_ids               = (known after apply)

      + capacity_reservation_specification (known after apply)

      + cpu_options (known after apply)

      + ebs_block_device (known after apply)

      + enclave_options (known after apply)

      + ephemeral_block_device (known after apply)

      + instance_market_options (known after apply)

      + maintenance_options (known after apply)

      + metadata_options {
          + http_endpoint               = "enabled"
          + http_protocol_ipv6          = "disabled"
          + http_put_response_hop_limit = 1
          + http_tokens                 = "required"
          + instance_metadata_tags      = (known after apply)
        }

      + network_interface (known after apply)

      + primary_network_interface (known after apply)

      + private_dns_name_options (known after apply)

      + root_block_device {
          + delete_on_termination = true
          + device_name           = (known after apply)
          + encrypted             = true
          + iops                  = (known after apply)
          + kms_key_id            = (known after apply)
          + tags_all              = (known after apply)
          + throughput            = (known after apply)
          + volume_id             = (known after apply)
          + volume_size           = 20
          + volume_type           = "gp3"
        }

      + secondary_network_interface (known after apply)
    }

  # aws_instance.web will be created
  + resource "aws_instance" "web" {
      + ami                                  = "ami-0a084a1652a5603a3"
      + arn                                  = (known after apply)
      + associate_public_ip_address          = true
      + availability_zone                    = (known after apply)
      + disable_api_stop                     = (known after apply)
      + disable_api_termination              = (known after apply)
      + ebs_optimized                        = (known after apply)
      + enable_primary_ipv6                  = (known after apply)
      + force_destroy                        = false
      + get_password_data                    = false
      + host_id                              = (known after apply)
      + host_resource_group_arn              = (known after apply)
      + iam_instance_profile                 = (known after apply)
      + id                                   = (known after apply)
      + instance_initiated_shutdown_behavior = (known after apply)
      + instance_lifecycle                   = (known after apply)
      + instance_state                       = (known after apply)
      + instance_type                        = "t3.small"
      + ipv6_address_count                   = (known after apply)
      + ipv6_addresses                       = (known after apply)
      + key_name                             = "votingapp-dev-delorian"
      + monitoring                           = (known after apply)
      + outpost_arn                          = (known after apply)
      + password_data                        = (known after apply)
      + placement_group                      = (known after apply)
      + placement_group_id                   = (known after apply)
      + placement_partition_number           = (known after apply)
      + primary_network_interface_id         = (known after apply)
      + private_dns                          = (known after apply)
      + private_ip                           = (known after apply)
      + public_dns                           = (known after apply)
      + public_ip                            = (known after apply)
      + region                               = "us-east-1"
      + secondary_private_ips                = (known after apply)
      + security_groups                      = (known after apply)
      + source_dest_check                    = true
      + spot_instance_request_id             = (known after apply)
      + subnet_id                            = (known after apply)
      + tags                                 = {
          + "Name" = "web-server"
        }
      + tags_all                             = {
          + "Name"    = "web-server"
          + "Project" = "votingapp"
          + "student" = "dev-delorian"
        }
      + tenancy                              = (known after apply)
      + user_data_base64                     = (known after apply)
      + user_data_replace_on_change          = false
      + volume_tags                          = {
          + "Name" = "votingapp-web-root-dev-delorian"
        }
      + vpc_security_group_ids               = (known after apply)

      + capacity_reservation_specification (known after apply)

      + cpu_options (known after apply)

      + ebs_block_device (known after apply)

      + enclave_options (known after apply)

      + ephemeral_block_device (known after apply)

      + instance_market_options (known after apply)

      + maintenance_options (known after apply)

      + metadata_options {
          + http_endpoint               = "enabled"
          + http_protocol_ipv6          = "disabled"
          + http_put_response_hop_limit = 1
          + http_tokens                 = "required"
          + instance_metadata_tags      = (known after apply)
        }

      + network_interface (known after apply)

      + primary_network_interface (known after apply)

      + private_dns_name_options (known after apply)

      + root_block_device {
          + delete_on_termination = true
          + device_name           = (known after apply)
          + encrypted             = true
          + iops                  = (known after apply)
          + kms_key_id            = (known after apply)
          + tags_all              = (known after apply)
          + throughput            = (known after apply)
          + volume_id             = (known after apply)
          + volume_size           = 20
          + volume_type           = "gp3"
        }

      + secondary_network_interface (known after apply)
    }

  # aws_instance.worker will be created
  + resource "aws_instance" "worker" {
      + ami                                  = "ami-0a084a1652a5603a3"
      + arn                                  = (known after apply)
      + associate_public_ip_address          = false
      + availability_zone                    = (known after apply)
      + disable_api_stop                     = (known after apply)
      + disable_api_termination              = (known after apply)
      + ebs_optimized                        = (known after apply)
      + enable_primary_ipv6                  = (known after apply)
      + force_destroy                        = false
      + get_password_data                    = false
      + host_id                              = (known after apply)
      + host_resource_group_arn              = (known after apply)
      + iam_instance_profile                 = (known after apply)
      + id                                   = (known after apply)
      + instance_initiated_shutdown_behavior = (known after apply)
      + instance_lifecycle                   = (known after apply)
      + instance_state                       = (known after apply)
      + instance_type                        = "t3.medium"
      + ipv6_address_count                   = (known after apply)
      + ipv6_addresses                       = (known after apply)
      + key_name                             = "votingapp-dev-delorian"
      + monitoring                           = (known after apply)
      + outpost_arn                          = (known after apply)
      + password_data                        = (known after apply)
      + placement_group                      = (known after apply)
      + placement_group_id                   = (known after apply)
      + placement_partition_number           = (known after apply)
      + primary_network_interface_id         = (known after apply)
      + private_dns                          = (known after apply)
      + private_ip                           = (known after apply)
      + public_dns                           = (known after apply)
      + public_ip                            = (known after apply)
      + region                               = "us-east-1"
      + secondary_private_ips                = (known after apply)
      + security_groups                      = (known after apply)
      + source_dest_check                    = true
      + spot_instance_request_id             = (known after apply)
      + subnet_id                            = (known after apply)
      + tags                                 = {
          + "Name" = "worker-server"
        }
      + tags_all                             = {
          + "Name"    = "worker-server"
          + "Project" = "votingapp"
          + "student" = "dev-delorian"
        }
      + tenancy                              = (known after apply)
      + user_data_base64                     = (known after apply)
      + user_data_replace_on_change          = false
      + volume_tags                          = {
          + "Name" = "votingapp-worker-root-dev-delorian"
        }
      + vpc_security_group_ids               = (known after apply)

      + capacity_reservation_specification (known after apply)

      + cpu_options (known after apply)

      + ebs_block_device (known after apply)

      + enclave_options (known after apply)

      + ephemeral_block_device (known after apply)

      + instance_market_options (known after apply)

      + maintenance_options (known after apply)

      + metadata_options {
          + http_endpoint               = "enabled"
          + http_protocol_ipv6          = "disabled"
          + http_put_response_hop_limit = 1
          + http_tokens                 = "required"
          + instance_metadata_tags      = (known after apply)
        }

      + network_interface (known after apply)

      + primary_network_interface (known after apply)

      + private_dns_name_options (known after apply)

      + root_block_device {
          + delete_on_termination = true
          + device_name           = (known after apply)
          + encrypted             = true
          + iops                  = (known after apply)
          + kms_key_id            = (known after apply)
          + tags_all              = (known after apply)
          + throughput            = (known after apply)
          + volume_id             = (known after apply)
          + volume_size           = 20
          + volume_type           = "gp3"
        }

      + secondary_network_interface (known after apply)
    }

  # aws_internet_gateway.main will be created
  + resource "aws_internet_gateway" "main" {
      + arn      = (known after apply)
      + id       = (known after apply)
      + owner_id = (known after apply)
      + region   = "us-east-1"
      + tags     = {
          + "Name" = "votingapp-igw-dev-delorian"
        }
      + tags_all = {
          + "Name"    = "votingapp-igw-dev-delorian"
          + "Project" = "votingapp"
          + "student" = "dev-delorian"
        }
      + vpc_id   = (known after apply)
    }

  # aws_key_pair.ssh will be created
  + resource "aws_key_pair" "ssh" {
      + arn             = (known after apply)
      + fingerprint     = (known after apply)
      + id              = (known after apply)
      + key_name        = "votingapp-dev-delorian"
      + key_name_prefix = (known after apply)
      + key_pair_id     = (known after apply)
      + key_type        = (known after apply)
      + public_key      = (known after apply)
      + region          = "us-east-1"
      + tags_all        = {
          + "Project" = "votingapp"
          + "student" = "dev-delorian"
        }
    }

  # aws_nat_gateway.main will be created
  + resource "aws_nat_gateway" "main" {
      + allocation_id                      = (known after apply)
      + association_id                     = (known after apply)
      + auto_provision_zones               = (known after apply)
      + auto_scaling_ips                   = (known after apply)
      + availability_mode                  = (known after apply)
      + connectivity_type                  = "public"
      + id                                 = (known after apply)
      + network_interface_id               = (known after apply)
      + private_ip                         = (known after apply)
      + public_ip                          = (known after apply)
      + region                             = "us-east-1"
      + regional_nat_gateway_address       = (known after apply)
      + regional_nat_gateway_auto_mode     = (known after apply)
      + route_table_id                     = (known after apply)
      + secondary_allocation_ids           = (known after apply)
      + secondary_private_ip_address_count = (known after apply)
      + secondary_private_ip_addresses     = (known after apply)
      + subnet_id                          = (known after apply)
      + tags                               = {
          + "Name" = "votingapp-nat-dev-delorian"
        }
      + tags_all                           = {
          + "Name"    = "votingapp-nat-dev-delorian"
          + "Project" = "votingapp"
          + "student" = "dev-delorian"
        }
      + vpc_id                             = (known after apply)
    }

  # aws_route_table.private will be created
  + resource "aws_route_table" "private" {
      + arn              = (known after apply)
      + id               = (known after apply)
      + owner_id         = (known after apply)
      + propagating_vgws = (known after apply)
      + region           = "us-east-1"
      + route            = [
          + {
              + cidr_block                 = "0.0.0.0/0"
              + nat_gateway_id             = (known after apply)
                # (12 unchanged attributes hidden)
            },
        ]
      + tags             = {
          + "Name" = "votingapp-private-rt-dev-delorian"
        }
      + tags_all         = {
          + "Name"    = "votingapp-private-rt-dev-delorian"
          + "Project" = "votingapp"
          + "student" = "dev-delorian"
        }
      + vpc_id           = (known after apply)
    }

  # aws_route_table.public will be created
  + resource "aws_route_table" "public" {
      + arn              = (known after apply)
      + id               = (known after apply)
      + owner_id         = (known after apply)
      + propagating_vgws = (known after apply)
      + region           = "us-east-1"
      + route            = [
          + {
              + cidr_block                 = "0.0.0.0/0"
              + gateway_id                 = (known after apply)
                # (12 unchanged attributes hidden)
            },
        ]
      + tags             = {
          + "Name" = "votingapp-public-rt-dev-delorian"
        }
      + tags_all         = {
          + "Name"    = "votingapp-public-rt-dev-delorian"
          + "Project" = "votingapp"
          + "student" = "dev-delorian"
        }
      + vpc_id           = (known after apply)
    }

  # aws_route_table_association.data will be created
  + resource "aws_route_table_association" "data" {
      + id             = (known after apply)
      + region         = "us-east-1"
      + route_table_id = (known after apply)
      + subnet_id      = (known after apply)
    }

  # aws_route_table_association.public will be created
  + resource "aws_route_table_association" "public" {
      + id             = (known after apply)
      + region         = "us-east-1"
      + route_table_id = (known after apply)
      + subnet_id      = (known after apply)
    }

  # aws_route_table_association.worker will be created
  + resource "aws_route_table_association" "worker" {
      + id             = (known after apply)
      + region         = "us-east-1"
      + route_table_id = (known after apply)
      + subnet_id      = (known after apply)
    }

  # aws_security_group.data will be created
  + resource "aws_security_group" "data" {
      + arn                    = (known after apply)
      + description            = "Security group for the data server"
      + egress                 = (known after apply)
      + id                     = (known after apply)
      + ingress                = (known after apply)
      + name                   = "votingapp-data-dev-delorian"
      + name_prefix            = (known after apply)
      + owner_id               = (known after apply)
      + region                 = "us-east-1"
      + revoke_rules_on_delete = false
      + tags                   = {
          + "Name" = "votingapp-data-sg-dev-delorian"
        }
      + tags_all               = {
          + "Name"    = "votingapp-data-sg-dev-delorian"
          + "Project" = "votingapp"
          + "student" = "dev-delorian"
        }
      + vpc_id                 = (known after apply)
    }

  # aws_security_group.web will be created
  + resource "aws_security_group" "web" {
      + arn                    = (known after apply)
      + description            = "Security group for the web server"
      + egress                 = (known after apply)
      + id                     = (known after apply)
      + ingress                = (known after apply)
      + name                   = "votingapp-web-dev-delorian"
      + name_prefix            = (known after apply)
      + owner_id               = (known after apply)
      + region                 = "us-east-1"
      + revoke_rules_on_delete = false
      + tags                   = {
          + "Name" = "votingapp-web-sg-dev-delorian"
        }
      + tags_all               = {
          + "Name"    = "votingapp-web-sg-dev-delorian"
          + "Project" = "votingapp"
          + "student" = "dev-delorian"
        }
      + vpc_id                 = (known after apply)
    }

  # aws_security_group.worker will be created
  + resource "aws_security_group" "worker" {
      + arn                    = (known after apply)
      + description            = "Security group for the worker server"
      + egress                 = (known after apply)
      + id                     = (known after apply)
      + ingress                = (known after apply)
      + name                   = "votingapp-worker-dev-delorian"
      + name_prefix            = (known after apply)
      + owner_id               = (known after apply)
      + region                 = "us-east-1"
      + revoke_rules_on_delete = false
      + tags                   = {
          + "Name" = "votingapp-worker-sg-dev-delorian"
        }
      + tags_all               = {
          + "Name"    = "votingapp-worker-sg-dev-delorian"
          + "Project" = "votingapp"
          + "student" = "dev-delorian"
        }
      + vpc_id                 = (known after apply)
    }

  # aws_subnet.data will be created
  + resource "aws_subnet" "data" {
      + arn                                            = (known after apply)
      + assign_ipv6_address_on_creation                = false
      + availability_zone                              = "us-east-1a"
      + availability_zone_id                           = (known after apply)
      + cidr_block                                     = "10.40.21.0/24"
      + enable_dns64                                   = false
      + enable_resource_name_dns_a_record_on_launch    = false
      + enable_resource_name_dns_aaaa_record_on_launch = false
      + id                                             = (known after apply)
      + ipv6_cidr_block                                = (known after apply)
      + ipv6_cidr_block_association_id                 = (known after apply)
      + ipv6_native                                    = false
      + map_public_ip_on_launch                        = false
      + network_firewall_connectivity_type             = (known after apply)
      + owner_id                                       = (known after apply)
      + private_dns_hostname_type_on_launch            = (known after apply)
      + region                                         = "us-east-1"
      + tags                                           = {
          + "Name" = "votingapp-data-dev-delorian"
        }
      + tags_all                                       = {
          + "Name"    = "votingapp-data-dev-delorian"
          + "Project" = "votingapp"
          + "student" = "dev-delorian"
        }
      + vpc_id                                         = (known after apply)
    }

  # aws_subnet.public will be created
  + resource "aws_subnet" "public" {
      + arn                                            = (known after apply)
      + assign_ipv6_address_on_creation                = false
      + availability_zone                              = "us-east-1a"
      + availability_zone_id                           = (known after apply)
      + cidr_block                                     = "10.40.1.0/24"
      + enable_dns64                                   = false
      + enable_resource_name_dns_a_record_on_launch    = false
      + enable_resource_name_dns_aaaa_record_on_launch = false
      + id                                             = (known after apply)
      + ipv6_cidr_block                                = (known after apply)
      + ipv6_cidr_block_association_id                 = (known after apply)
      + ipv6_native                                    = false
      + map_public_ip_on_launch                        = true
      + network_firewall_connectivity_type             = (known after apply)
      + owner_id                                       = (known after apply)
      + private_dns_hostname_type_on_launch            = (known after apply)
      + region                                         = "us-east-1"
      + tags                                           = {
          + "Name" = "votingapp-public-dev-delorian"
        }
      + tags_all                                       = {
          + "Name"    = "votingapp-public-dev-delorian"
          + "Project" = "votingapp"
          + "student" = "dev-delorian"
        }
      + vpc_id                                         = (known after apply)
    }

  # aws_subnet.worker will be created
  + resource "aws_subnet" "worker" {
      + arn                                            = (known after apply)
      + assign_ipv6_address_on_creation                = false
      + availability_zone                              = "us-east-1a"
      + availability_zone_id                           = (known after apply)
      + cidr_block                                     = "10.40.11.0/24"
      + enable_dns64                                   = false
      + enable_resource_name_dns_a_record_on_launch    = false
      + enable_resource_name_dns_aaaa_record_on_launch = false
      + id                                             = (known after apply)
      + ipv6_cidr_block                                = (known after apply)
      + ipv6_cidr_block_association_id                 = (known after apply)
      + ipv6_native                                    = false
      + map_public_ip_on_launch                        = false
      + network_firewall_connectivity_type             = (known after apply)
      + owner_id                                       = (known after apply)
      + private_dns_hostname_type_on_launch            = (known after apply)
      + region                                         = "us-east-1"
      + tags                                           = {
          + "Name" = "votingapp-worker-dev-delorian"
        }
      + tags_all                                       = {
          + "Name"    = "votingapp-worker-dev-delorian"
          + "Project" = "votingapp"
          + "student" = "dev-delorian"
        }
      + vpc_id                                         = (known after apply)
    }

  # aws_vpc.main will be created
  + resource "aws_vpc" "main" {
      + arn                                  = (known after apply)
      + cidr_block                           = "10.40.0.0/16"
      + default_network_acl_id               = (known after apply)
      + default_route_table_id               = (known after apply)
      + default_security_group_id            = (known after apply)
      + dhcp_options_id                      = (known after apply)
      + enable_dns_hostnames                 = true
      + enable_dns_support                   = true
      + enable_network_address_usage_metrics = (known after apply)
      + id                                   = (known after apply)
      + instance_tenancy                     = "default"
      + ipv6_association_id                  = (known after apply)
      + ipv6_cidr_block                      = (known after apply)
      + ipv6_cidr_block_network_border_group = (known after apply)
      + main_route_table_id                  = (known after apply)
      + network_firewall_association         = (known after apply)
      + owner_id                             = (known after apply)
      + region                               = "us-east-1"
      + tags                                 = {
          + "Name" = "votingapp-vpc-dev-delorian"
        }
      + tags_all                             = {
          + "Name"    = "votingapp-vpc-dev-delorian"
          + "Project" = "votingapp"
          + "student" = "dev-delorian"
        }
    }

  # aws_vpc_security_group_egress_rule.data_all will be created
  + resource "aws_vpc_security_group_egress_rule" "data_all" {
      + arn                    = (known after apply)
      + cidr_ipv4              = "0.0.0.0/0"
      + description            = "Allow all outbound IPv4 traffic"
      + id                     = (known after apply)
      + ip_protocol            = "-1"
      + region                 = "us-east-1"
      + security_group_id      = (known after apply)
      + security_group_rule_id = (known after apply)
      + tags_all               = {
          + "Project" = "votingapp"
          + "student" = "dev-delorian"
        }
    }

  # aws_vpc_security_group_egress_rule.web_all will be created
  + resource "aws_vpc_security_group_egress_rule" "web_all" {
      + arn                    = (known after apply)
      + cidr_ipv4              = "0.0.0.0/0"
      + description            = "Allow all outbound IPv4 traffic"
      + id                     = (known after apply)
      + ip_protocol            = "-1"
      + region                 = "us-east-1"
      + security_group_id      = (known after apply)
      + security_group_rule_id = (known after apply)
      + tags_all               = {
          + "Project" = "votingapp"
          + "student" = "dev-delorian"
        }
    }

  # aws_vpc_security_group_egress_rule.worker_all will be created
  + resource "aws_vpc_security_group_egress_rule" "worker_all" {
      + arn                    = (known after apply)
      + cidr_ipv4              = "0.0.0.0/0"
      + description            = "Allow all outbound IPv4 traffic"
      + id                     = (known after apply)
      + ip_protocol            = "-1"
      + region                 = "us-east-1"
      + security_group_id      = (known after apply)
      + security_group_rule_id = (known after apply)
      + tags_all               = {
          + "Project" = "votingapp"
          + "student" = "dev-delorian"
        }
    }

  # aws_vpc_security_group_ingress_rule.data_postgres_web will be created
  + resource "aws_vpc_security_group_ingress_rule" "data_postgres_web" {
      + arn                          = (known after apply)
      + description                  = "PostgreSQL from web server"
      + from_port                    = 5432
      + id                           = (known after apply)
      + ip_protocol                  = "tcp"
      + referenced_security_group_id = (known after apply)
      + region                       = "us-east-1"
      + security_group_id            = (known after apply)
      + security_group_rule_id       = (known after apply)
      + tags_all                     = {
          + "Project" = "votingapp"
          + "student" = "dev-delorian"
        }
      + to_port                      = 5432
    }

  # aws_vpc_security_group_ingress_rule.data_postgres_worker will be created
  + resource "aws_vpc_security_group_ingress_rule" "data_postgres_worker" {
      + arn                          = (known after apply)
      + description                  = "PostgreSQL from worker server"
      + from_port                    = 5432
      + id                           = (known after apply)
      + ip_protocol                  = "tcp"
      + referenced_security_group_id = (known after apply)
      + region                       = "us-east-1"
      + security_group_id            = (known after apply)
      + security_group_rule_id       = (known after apply)
      + tags_all                     = {
          + "Project" = "votingapp"
          + "student" = "dev-delorian"
        }
      + to_port                      = 5432
    }

  # aws_vpc_security_group_ingress_rule.data_redis_web will be created
  + resource "aws_vpc_security_group_ingress_rule" "data_redis_web" {
      + arn                          = (known after apply)
      + description                  = "Redis from web server"
      + from_port                    = 6379
      + id                           = (known after apply)
      + ip_protocol                  = "tcp"
      + referenced_security_group_id = (known after apply)
      + region                       = "us-east-1"
      + security_group_id            = (known after apply)
      + security_group_rule_id       = (known after apply)
      + tags_all                     = {
          + "Project" = "votingapp"
          + "student" = "dev-delorian"
        }
      + to_port                      = 6379
    }

  # aws_vpc_security_group_ingress_rule.data_redis_worker will be created
  + resource "aws_vpc_security_group_ingress_rule" "data_redis_worker" {
      + arn                          = (known after apply)
      + description                  = "Redis from worker server"
      + from_port                    = 6379
      + id                           = (known after apply)
      + ip_protocol                  = "tcp"
      + referenced_security_group_id = (known after apply)
      + region                       = "us-east-1"
      + security_group_id            = (known after apply)
      + security_group_rule_id       = (known after apply)
      + tags_all                     = {
          + "Project" = "votingapp"
          + "student" = "dev-delorian"
        }
      + to_port                      = 6379
    }

  # aws_vpc_security_group_ingress_rule.data_ssh will be created
  + resource "aws_vpc_security_group_ingress_rule" "data_ssh" {
      + arn                          = (known after apply)
      + description                  = "SSH from web server"
      + from_port                    = 22
      + id                           = (known after apply)
      + ip_protocol                  = "tcp"
      + referenced_security_group_id = (known after apply)
      + region                       = "us-east-1"
      + security_group_id            = (known after apply)
      + security_group_rule_id       = (known after apply)
      + tags_all                     = {
          + "Project" = "votingapp"
          + "student" = "dev-delorian"
        }
      + to_port                      = 22
    }

  # aws_vpc_security_group_ingress_rule.web_result will be created
  + resource "aws_vpc_security_group_ingress_rule" "web_result" {
      + arn                    = (known after apply)
      + cidr_ipv4              = "0.0.0.0/0"
      + description            = "Public access to Result"
      + from_port              = 8080
      + id                     = (known after apply)
      + ip_protocol            = "tcp"
      + region                 = "us-east-1"
      + security_group_id      = (known after apply)
      + security_group_rule_id = (known after apply)
      + tags_all               = {
          + "Project" = "votingapp"
          + "student" = "dev-delorian"
        }
      + to_port                = 8080
    }

  # aws_vpc_security_group_ingress_rule.web_ssh will be created
  + resource "aws_vpc_security_group_ingress_rule" "web_ssh" {
      + arn                    = (known after apply)
      + cidr_ipv4              = "176.2.15.31/32"
      + description            = "SSH from administrator"
      + from_port              = 22
      + id                     = (known after apply)
      + ip_protocol            = "tcp"
      + region                 = "us-east-1"
      + security_group_id      = (known after apply)
      + security_group_rule_id = (known after apply)
      + tags_all               = {
          + "Project" = "votingapp"
          + "student" = "dev-delorian"
        }
      + to_port                = 22
    }

  # aws_vpc_security_group_ingress_rule.web_vote will be created
  + resource "aws_vpc_security_group_ingress_rule" "web_vote" {
      + arn                    = (known after apply)
      + cidr_ipv4              = "0.0.0.0/0"
      + description            = "Public access to Vote"
      + from_port              = 80
      + id                     = (known after apply)
      + ip_protocol            = "tcp"
      + region                 = "us-east-1"
      + security_group_id      = (known after apply)
      + security_group_rule_id = (known after apply)
      + tags_all               = {
          + "Project" = "votingapp"
          + "student" = "dev-delorian"
        }
      + to_port                = 80
    }

  # aws_vpc_security_group_ingress_rule.worker_ssh will be created
  + resource "aws_vpc_security_group_ingress_rule" "worker_ssh" {
      + arn                          = (known after apply)
      + description                  = "SSH from web server"
      + from_port                    = 22
      + id                           = (known after apply)
      + ip_protocol                  = "tcp"
      + referenced_security_group_id = (known after apply)
      + region                       = "us-east-1"
      + security_group_id            = (known after apply)
      + security_group_rule_id       = (known after apply)
      + tags_all                     = {
          + "Project" = "votingapp"
          + "student" = "dev-delorian"
        }
      + to_port                      = 22
    }

  # local_sensitive_file.ssh will be created
  + resource "local_sensitive_file" "ssh" {
      + content              = (sensitive value)
      + content_base64sha256 = (known after apply)
      + content_base64sha512 = (known after apply)
      + content_md5          = (known after apply)
      + content_sha1         = (known after apply)
      + content_sha256       = (known after apply)
      + content_sha512       = (known after apply)
      + directory_permission = "0700"
      + file_permission      = "0600"
      + filename             = "./../votingapp.pem"
      + id                   = (known after apply)
    }

  # tls_private_key.ssh will be created
  + resource "tls_private_key" "ssh" {
      + algorithm                     = "ED25519"
      + ecdsa_curve                   = "P224"
      + id                            = (known after apply)
      + private_key_openssh           = (sensitive value)
      + private_key_pem               = (sensitive value)
      + private_key_pem_pkcs8         = (sensitive value)
      + public_key_fingerprint_md5    = (known after apply)
      + public_key_fingerprint_sha256 = (known after apply)
      + public_key_openssh            = (known after apply)
      + public_key_pem                = (known after apply)
      + rsa_bits                      = 2048
    }

Plan: 33 to add, 0 to change, 0 to destroy.

Changes to Outputs:
  + data_private_ip   = (known after apply)
  + result_url        = (known after apply)
  + vote_url          = (known after apply)
  + web_private_ip    = (known after apply)
  + web_public_ip     = (known after apply)
  + worker_private_ip = (known after apply)

────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────

Saved the plan to: tfplan

To perform exactly these actions, run the following command to apply:
    terraform apply "tfplan"
Releasing state lock. This may take a few moments...
```

```console
$ terraform -chdir=terraform apply tfplan
tls_private_key.ssh: Creating...
tls_private_key.ssh: Creation complete after 1s [id=056f02b2ab5675c7912adb15dc28f0f4a91a13a8]
local_sensitive_file.ssh: Creating...
local_sensitive_file.ssh: Creation complete after 0s [id=0e5e33023b1a14dd2255460612bd5274b8577e12]
aws_key_pair.ssh: Creating...
aws_vpc.main: Creating...
aws_eip.nat: Creating...
aws_key_pair.ssh: Creation complete after 1s [id=votingapp-dev-delorian]
aws_eip.nat: Creation complete after 3s [id=eipalloc-00682cce1e1817adf]
aws_vpc.main: Creation complete after 4s [id=vpc-00d5adc1d73fe3ca1]
aws_internet_gateway.main: Creating...
aws_security_group.web: Creating...
aws_subnet.data: Creating...
aws_subnet.worker: Creating...
aws_security_group.data: Creating...
aws_subnet.public: Creating...
aws_security_group.worker: Creating...
aws_internet_gateway.main: Creation complete after 1s [id=igw-011187a99f4e04753]
aws_route_table.public: Creating...
aws_subnet.worker: Creation complete after 1s [id=subnet-0c030c47ab7ed97d9]
aws_subnet.data: Creation complete after 1s [id=subnet-03c402b63e43ca5d1]
aws_route_table.public: Creation complete after 2s [id=rtb-09a6f1989f2c5f066]
aws_security_group.data: Creation complete after 3s [id=sg-0f770201a07e22b51]
aws_instance.data: Creating...
aws_security_group.web: Creation complete after 3s [id=sg-0925155e366e006ca]
aws_vpc_security_group_ingress_rule.web_ssh: Creating...
aws_vpc_security_group_egress_rule.data_all: Creating...
aws_vpc_security_group_ingress_rule.data_postgres_web: Creating...
aws_vpc_security_group_ingress_rule.web_result: Creating...
aws_vpc_security_group_egress_rule.web_all: Creating...
aws_vpc_security_group_ingress_rule.data_redis_web: Creating...
aws_vpc_security_group_ingress_rule.web_vote: Creating...
aws_security_group.worker: Creation complete after 3s [id=sg-0dc92e82a6a30c07d]
aws_vpc_security_group_ingress_rule.data_ssh: Creating...
aws_vpc_security_group_ingress_rule.web_ssh: Creation complete after 1s [id=sgr-0adf9a1dabff3924d]
aws_vpc_security_group_ingress_rule.data_postgres_web: Creation complete after 1s [id=sgr-0e93f49cdd5d3d18d]
aws_vpc_security_group_ingress_rule.data_redis_worker: Creating...
aws_vpc_security_group_ingress_rule.data_postgres_worker: Creating...
aws_vpc_security_group_ingress_rule.data_redis_web: Creation complete after 1s [id=sgr-0cbbcfcde7b2fccd0]
aws_vpc_security_group_ingress_rule.web_vote: Creation complete after 1s [id=sgr-0f9bdf9cfc726c4e3]
aws_vpc_security_group_egress_rule.worker_all: Creating...
aws_instance.worker: Creating...
aws_vpc_security_group_ingress_rule.web_result: Creation complete after 1s [id=sgr-06a2f6c65c7107e68]
aws_vpc_security_group_ingress_rule.worker_ssh: Creating...
aws_vpc_security_group_egress_rule.web_all: Creation complete after 1s [id=sgr-06d20a15ae1b75e16]
aws_vpc_security_group_ingress_rule.data_ssh: Creation complete after 0s [id=sgr-0d23c8ee9520055af]
aws_vpc_security_group_egress_rule.worker_all: Creation complete after 0s [id=sgr-049ed3c478d780cdd]
aws_vpc_security_group_egress_rule.data_all: Creation complete after 1s [id=sgr-0a0e42d67eaada4fe]
aws_vpc_security_group_ingress_rule.data_redis_worker: Creation complete after 0s [id=sgr-009e79abea847c12f]
aws_vpc_security_group_ingress_rule.data_postgres_worker: Creation complete after 0s [id=sgr-0a725b3f9444d2cb3]
aws_vpc_security_group_ingress_rule.worker_ssh: Creation complete after 1s [id=sgr-01f5ecfcc33489c24]
aws_subnet.public: Still creating... [00m10s elapsed]
aws_subnet.public: Creation complete after 12s [id=subnet-0f5de23cde16a829d]
aws_route_table_association.public: Creating...
aws_nat_gateway.main: Creating...
aws_instance.web: Creating...
aws_instance.data: Still creating... [00m10s elapsed]
aws_route_table_association.public: Creation complete after 1s [id=rtbassoc-0d0423601018f4ab4]
aws_instance.worker: Still creating... [00m10s elapsed]
aws_instance.worker: Creation complete after 16s [id=i-0d5efec2a848a3e8d]
aws_instance.data: Creation complete after 18s [id=i-03f5bc02cd1686ac2]
aws_nat_gateway.main: Still creating... [00m10s elapsed]
aws_instance.web: Still creating... [00m10s elapsed]
aws_instance.web: Creation complete after 16s [id=i-0a7d95da78b55f236]
aws_nat_gateway.main: Still creating... [00m20s elapsed]
aws_nat_gateway.main: Still creating... [00m30s elapsed]
aws_nat_gateway.main: Still creating... [00m40s elapsed]
aws_nat_gateway.main: Still creating... [00m50s elapsed]
aws_nat_gateway.main: Still creating... [01m00s elapsed]
aws_nat_gateway.main: Still creating... [01m10s elapsed]
aws_nat_gateway.main: Still creating... [01m20s elapsed]
aws_nat_gateway.main: Still creating... [01m30s elapsed]
aws_nat_gateway.main: Still creating... [01m40s elapsed]
aws_nat_gateway.main: Still creating... [01m50s elapsed]
aws_nat_gateway.main: Creation complete after 1m57s [id=nat-0120b4ee77074e9c2]
aws_route_table.private: Creating...
aws_route_table.private: Creation complete after 2s [id=rtb-0cb6ad1db82ad8248]
aws_route_table_association.data: Creating...
aws_route_table_association.worker: Creating...
aws_route_table_association.data: Creation complete after 1s [id=rtbassoc-078f07bb958b10072]
aws_route_table_association.worker: Creation complete after 1s [id=rtbassoc-0407ce1958cb70636]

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
|--------|---------------|--------------|----------------|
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

| Parameter             | Purpose                              |
|-----------------------|--------------------------------------|
| Host                  | SSH connection alias or pattern      |
| HostName              | Actual destination IP address        |
| User                  | Remote Linux user                    |
| IdentityFile          | Path to the private SSH key          |
| IdentitiesOnly        | Use explicitly configured identities |
| UserKnownHostsFile    | Project-specific known hosts file    |
| StrictHostKeyChecking | Host key verification policy         |
| ProxyJump             | Intermediate SSH jump host           |
| ServerAliveInterval   | Keepalive interval in seconds        |
| ServerAliveCountMax   | Maximum unanswered keepalive messages|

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
