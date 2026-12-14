# The SSH key pair for the three servers, created by Terraform. deploy.sh and the checker expect:
#   - the key pair is named votingapp-<your handle> (the whole class shares one AWS account)
#   - the private key is written to votingapp.pem in the root of the repository (never commit it)
#   - all three servers use this one key pair

resource "tls_private_key" "ssh" {
  algorithm = "ED25519"
}

resource "aws_key_pair" "ssh" {
  key_name   = "votingapp-${local.student}"
  public_key = tls_private_key.ssh.public_key_openssh
}

resource "local_sensitive_file" "ssh" {
  content         = tls_private_key.ssh.private_key_pem
  filename        = "${path.module}/../votingapp.pem"
  file_permission = "0600"
}
