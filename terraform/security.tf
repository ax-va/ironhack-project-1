# The firewall: one security group per machine (web-server, worker-server, data-server).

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

# SSH from Web Server

resource "aws_vpc_security_group_ingress_rule" "worker_ssh" {
  security_group_id            = aws_security_group.worker.id
  description                  = "SSH from web server"
  referenced_security_group_id = aws_security_group.web.id
  ip_protocol                  = "tcp"
  from_port                    = 22
  to_port                      = 22
}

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
