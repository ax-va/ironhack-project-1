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

## 2.5: VPC & Subnets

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

```htc
# Elastic IP for NAT Gateway

resource "aws_eip" "nat" {
  domain = "vpc"

  tags = {
    Name = "votingapp-nat-eip-${local.student}"
  }
}
```

#### NAT Gateway

```htc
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

```htc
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

```htc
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

```htc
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

```htc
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


