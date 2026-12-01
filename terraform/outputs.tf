output "aws_account_id" {
  description = "AWS Account ID"
  value       = data.aws_caller_identity.current.account_id
}

output "aws_region" {
  description = "Provisioned AWS Region"
  value       = var.aws_region
}

output "ecr_registry_url" {
  description = "Base Amazon ECR registry URL"
  value       = "${data.aws_caller_identity.current.account_id}.dkr.ecr.${var.aws_region}.amazonaws.com"
}

output "ecr_repository_urls" {
  description = "Map of service name to Amazon ECR repository URL"
  value       = { for k, repo in aws_ecr_repository.microservices : k => repo.repository_url }
}

output "ec2_instance_id" {
  description = "EC2 instance ID"
  value       = aws_instance.app_host.id
}

output "ec2_public_ip" {
  description = "Public IP address of the EC2 host"
  value       = aws_instance.app_host.public_ip
}

output "ec2_public_dns" {
  description = "Public DNS hostname of the EC2 host"
  value       = aws_instance.app_host.public_dns
}

output "nginx_gateway_url" {
  description = "Public URL for the Nginx reverse proxy"
  value       = "http://${aws_instance.app_host.public_ip}"
}

output "prometheus_url" {
  description = "Restricted Prometheus URL (approved admin IP only)"
  value       = "http://${aws_instance.app_host.public_ip}:9090"
}

output "grafana_url" {
  description = "Restricted Grafana URL (approved admin IP only)"
  value       = "http://${aws_instance.app_host.public_ip}:3000"
}

output "ssh_command" {
  description = "SSH command to connect to the EC2 host"
  value       = "ssh ubuntu@${aws_instance.app_host.public_ip}"
}
