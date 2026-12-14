# The network: a VPC, a public subnet and private subnets, an Internet Gateway, a NAT Gateway and the route tables.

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
