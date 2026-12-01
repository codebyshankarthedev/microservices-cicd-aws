# Deployment and Rollback Guide

## 1. Release Versioning & Tagging Standard
Every Jenkins pipeline build produces immutable versioned images for all three microservices:
- `<ECR_REGISTRY>/microservices-cicd-user-service:v<BUILD_NUMBER>-<GIT_SHORT_SHA>`
- `<ECR_REGISTRY>/microservices-cicd-product-service:v<BUILD_NUMBER>-<GIT_SHORT_SHA>`
- `<ECR_REGISTRY>/microservices-cicd-order-service:v<BUILD_NUMBER>-<GIT_SHORT_SHA>`

Each release also updates the floating `:latest` tag for convenience, while EC2 deployments pin the exact `v<BUILD_NUMBER>-<GIT_SHORT_SHA>` tag in `/opt/microservices/.env` and `/opt/microservices/.current_tag`.

## 2. Automated Deployment Procedure (Jenkins -> ECR -> EC2)
1. Developer pushes a commit or merges a Pull Request into `develop` / `main`.
2. GitHub webhook (or Jenkins SCM poll) triggers the pipeline defined in `Jenkinsfile`.
3. Pipeline stages execute in order:
   - **Checkout**: Clones the repository and computes `IMAGE_TAG=v<BUILD>-<SHA>`.
   - **Validate**: Checks `docker-compose.yml` & `docker-compose.prod.yml` syntax, Python compilation (`py_compile`), and `nginx -t`.
   - **Build**: Builds the 3 Flask microservice images from the hardened root `Dockerfile`.
   - **Tag**: Tags images with `ECR_REGISTRY` and `IMAGE_TAG`.
   - **Test**: Runs unit tests (`user-service/test-app.py`, `product-service/test-app.py`) and `order-service` smoke tests inside built containers.
   - **Push to ECR**: Authenticates via Jenkins AWS credentials and pushes versioned + `latest` tags to the 3 ECR repositories in `ap-south-1`.
   - **Deploy to EC2**: Copies `docker-compose.prod.yml`, `nginx/`, `monitoring/`, and `scripts/` to `/opt/microservices/` and executes `scripts/deploy.sh`.
   - **Verify**: Probes `/health`, `/users`, `/products`, and `/orders` via Nginx on EC2 and verifies HTTP `200` and container health status.

## 3. How EC2 Authenticates to Amazon ECR
The EC2 instance runs with an IAM Instance Profile (`microservices-cicd-ec2-instance-profile`) attached to `microservices-cicd-ec2-ecr-role`. No static AWS keys are stored on the EC2 host. `scripts/deploy.sh` fetches short-lived ECR tokens via IMDSv2:
```bash
aws ecr get-login-password --region ap-south-1 | docker login --username AWS --password-stdin <ECR_REGISTRY>
```

## 4. Rollback & Recovery Procedure
`scripts/deploy.sh` records the previous healthy image tag in `/opt/microservices/.previous_tag` before updating `.current_tag`.

### Option A: Automated Rollback via Jenkins
1. Open the Jenkins job and choose **Build with Parameters**.
2. Set `ACTION = rollback`.
3. Optionally specify `ROLLBACK_TAG` (or leave blank to automatically revert to `.previous_tag`).
4. Jenkins invokes `scripts/rollback.sh` on EC2, pulls the target ECR image tag, restarts containers, and re-runs the `Verify` stage.

### Option B: Manual Emergency Rollback on EC2
```bash
ssh ubuntu@<EC2_PUBLIC_IP>
cd /opt/microservices
./scripts/rollback.sh <ECR_REGISTRY> ap-south-1
```
To roll back to a specific historical version:
```bash
./scripts/rollback.sh <ECR_REGISTRY> ap-south-1 v12-a1b2c3d
```
