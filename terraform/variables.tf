# DONE FOR YOU: the region. verify-teardown.sh reads it from here, so set it only here.
# Add your own variables below (for example, the address that may SSH in).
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
