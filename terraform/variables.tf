variable "aws_region" {
  description = "AWS region to provision resources in"
  type        = string
  default     = "ap-south-1"
}

variable "project_name" {
  description = "Prefix for all created AWS resources"
  type        = string
  default     = "microservices-cicd"
}

variable "environment" {
  description = "Deployment environment label"
  type        = string
  default     = "prod"
}

variable "instance_type" {
  description = "EC2 instance type (t3.micro is Free Tier eligible in ap-south-1)"
  type        = string
  default     = "t3.micro"
}

variable "allowed_ssh_cidr" {
  description = "Approved public IP CIDR allowed for SSH (port 22)"
  type        = string
}

variable "allowed_admin_cidr" {
  description = "Approved public IP CIDR allowed for Prometheus (9090) and Grafana (3000)"
  type        = string
}

variable "allowed_app_cidr" {
  description = "CIDR allowed to access Nginx HTTP gateway (port 80)"
  type        = string
  default     = "0.0.0.0/0"
}

variable "public_key_path" {
  description = "Path to the SSH public key for EC2 access"
  type        = string
  default     = "~/.ssh/id_rsa.pub"
}

variable "ecr_repositories" {
  description = "List of microservice ECR repositories to create"
  type        = list(string)
  default     = ["user-service", "product-service", "order-service"]
}

variable "budget_limit_usd" {
  description = "Monthly AWS cost budget alert threshold in USD"
  type        = string
  default     = "5"
}

variable "budget_alert_email" {
  description = "Optional email address for AWS Budgets cost alert notifications"
  type        = string
  default     = ""
}
