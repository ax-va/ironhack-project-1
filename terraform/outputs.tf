# Outputs: whatever you need to reach and use your servers (the public address, the private addresses, the two URLs...).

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
