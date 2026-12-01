# Microservices CI/CD Automation, AWS Deployment & Monitoring

End-to-end DevOps implementation taking an open-source three-microservice e-commerce application (**User Service**, **Product Service**, **Order Service**) from GitHub source control through Jenkins CI/CD, Amazon ECR, Terraform-provisioned AWS EC2 (`ap-south-1`), Docker Compose + Nginx reverse proxy, and Prometheus + Grafana observability.

> **Base Application Source:** Derived from [tdixon05/ecommerce-microservices-python](https://github.com/tdixon05/ecommerce-microservices-python) (used strictly without adding application features; all work focuses on DevOps infrastructure, containerization, CI/CD, security, monitoring, and automation).

---

## Architecture

```mermaid
flowchart LR
    Dev["Developer Commit / PR"] --> GH["GitHub (codebyshankarthedev)"]
    GH -->|Webhook / Poll| J["Jenkins Pipeline (Local Docker)"]
    J -->|Build & Test| D["Docker Images (x3)"]
    D -->|Push Versioned Tags| ECR["Amazon ECR (x3 in ap-south-1)"]
    J -->|SSH + Deploy| EC2["AWS EC2 Ubuntu Host (t3.micro)"]
    EC2 -->|IAM Instance Role Pull| ECR

    subgraph EC2_Stack["EC2 Docker Compose Stack"]
        NGX["Nginx Reverse Proxy (:80)"]
        US["User Service (:5000 /users)"]
        PS["Product Service (:5000 /products)"]
        OS["Order Service (:5000 /orders)"]
        NGX --> US
        NGX --> PS
        NGX --> OS
        NE["Node Exporter"] --> PROM["Prometheus (:9090)"]
        BB["Blackbox Exporter"] --> PROM
        NXE["Nginx Exporter"] --> PROM
        PROM --> GRAF["Grafana (:3000)"]
    end
```

---

## Repository Structure

```text
.
├── Dockerfile                         # Hardened parameterized non-root image with HEALTHCHECK
├── docker-compose.yml                 # Local microservices + Nginx stack
├── docker-compose.monitoring.yml      # Local monitoring stack override (Prometheus/Grafana/Exporters)
├── docker-compose.prod.yml            # Production EC2 stack pulling versioned ECR images
├── Jenkinsfile                        # 8-stage CI/CD pipeline (Checkout -> Verify + Rollback)
├── .env.example                       # Environment variable template
├── user-service/                      # User microservice + unit tests
├── product-service/                   # Product microservice + unit tests
├── order-service/                     # Order microservice
├── nginx/
│   └── nginx.conf                     # Reverse proxy (/users, /products, /orders, /health, /nginx_status)
├── jenkins/
│   ├── Dockerfile                     # Jenkins LTS with Docker CLI, AWS CLI v2, Python 3, SSH
│   └── docker-compose.jenkins.yml     # Local Jenkins server bound to 127.0.0.1:8080
├── terraform/
│   ├── versions.tf                    # Terraform & AWS provider constraints
│   ├── variables.tf                   # Configurable inputs (region, instance type, allowed CIDRs)
│   ├── main.tf                        # EC2, 3x ECR repos, IAM role/profile, SG, Key Pair, Budget
│   ├── outputs.tf                     # IP, ECR URLs, SSH/service/monitoring URLs
│   ├── user_data.sh                   # EC2 Ubuntu bootstrap (Docker, Compose, AWS CLI v2, 2G swap)
│   └── terraform.tfvars.example       # Sample variable file (never commit real secrets/tfvars)
├── monitoring/
│   ├── blackbox/blackbox.yml          # HTTP 2xx endpoint probe config
│   ├── prometheus/
│   │   ├── prometheus.yml             # Scrape jobs (Node Exporter, Blackbox, Nginx Exporter)
│   │   └── alert_rules.yml            # Endpoint down, CPU, memory, disk alerts
│   └── grafana/
│       ├── provisioning/              # Auto-provisioned Prometheus datasource & dashboard provider
│       └── dashboards/
│           └── microservices-overview.json
├── scripts/
│   ├── deploy.sh                      # Idempotent ECR pull + Docker Compose deploy + tag tracking
│   └── rollback.sh                    # Rollback to .previous_tag or specified ECR tag
├── docs/
│   ├── DEPLOYMENT_AND_ROLLBACK.md     # Release tagging & rollback runbook
│   └── TROUBLESHOOTING_RUNBOOK.md     # Log inspection & failure simulation runbook
└── evidence/                          # Captured plan, pipeline, EC2, and Grafana evidence
```

---

## Prerequisites

- **Local Workstation:** Docker Desktop (with Docker Compose v2), Git, Terraform >= 1.5, AWS CLI v2
- **AWS Account:** IAM credentials configured locally (`aws configure`) with permissions for EC2, ECR, IAM, VPC Security Groups, and Budgets in `ap-south-1`
- **SSH Key Pair:** `~/.ssh/id_rsa` and `~/.ssh/id_rsa.pub`
- **GitHub:** Repository `codebyshankarthedev/microservices-cicd-aws`

---

## Quick Start

### 1. Local Microservices + Monitoring Validation
```bash
# Start all three microservices, Nginx gateway, and Prometheus/Grafana monitoring
docker compose -f docker-compose.yml -f docker-compose.monitoring.yml up -d --build

# Verify routing through Nginx
curl http://localhost/health
curl http://localhost/users
curl http://localhost/products
curl http://localhost/orders

# Run microservice unit tests inside containers
docker compose exec user-service python test-app.py
docker compose exec product-service python test-app.py
```
- **Nginx Gateway:** `http://localhost`
- **Prometheus:** `http://localhost:9090`
- **Grafana:** `http://localhost:3000` (default provisioned dashboard: *Microservices & AWS Host -> Microservices & AWS EC2 Monitoring*)

### 2. Provision AWS Infrastructure (Terraform)
```bash
cd terraform
cp terraform.tfvars.example terraform.tfvars
# Set allowed_ssh_cidr and allowed_admin_cidr to <YOUR_PUBLIC_IP>/32

terraform init
terraform validate
terraform plan -out=tfplan
terraform apply tfplan
```
Security controls enforced by Terraform:
- SSH (`22`), Prometheus (`9090`), and Grafana (`3000`) restricted strictly to your approved `/32` IP CIDR.
- EC2 authenticates to ECR via an IAM Instance Profile (`microservices-cicd-ec2-instance-profile`), with IMDSv2 enforced (`http_tokens = "required"`).
- EBS root volume encrypted (`gp3`, 20 GB).
- `terraform.tfstate` and `terraform.tfvars` excluded from Git via `.gitignore`.

### 3. Run Local Jenkins CI/CD Pipeline
```bash
cd jenkins
docker compose -f docker-compose.jenkins.yml up -d --build
```
Access Jenkins locally at `http://127.0.0.1:8080` (never exposed publicly) and configure:
1. Credentials:
   - `aws-credentials` (AWS Credentials: Access Key ID / Secret Access Key)
   - `ec2-ssh-key` (SSH Username `ubuntu` with Private Key)
   - `ec2-host` (Secret text: EC2 Public IP from `terraform output -raw ec2_public_ip`)
   - `ecr-registry` (Secret text: ECR Registry URL from `terraform output -raw ecr_registry_url`)
2. Multibranch / Pipeline job pointing to `https://github.com/codebyshankarthedev/microservices-cicd-aws.git` (`Jenkinsfile`), with GitHub webhook / SCM polling enabled.

### 4. Cleanup Procedure (Avoid Ongoing AWS Charges)
```bash
cd terraform
terraform destroy -auto-approve
```
Verify in AWS Console / CLI that the EC2 instance is terminated and the 3 ECR repositories (`force_delete = true`) are removed.
