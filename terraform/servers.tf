# The three servers. Tag Name them web-server, worker-server and data-server so the whole class talks about the same machines.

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
