#!/bin/bash
set -euo pipefail

ECR_REGISTRY="${1:?Usage: deploy.sh <ECR_REGISTRY> <IMAGE_TAG> <AWS_REGION>}"
IMAGE_TAG="${2:?Usage: deploy.sh <ECR_REGISTRY> <IMAGE_TAG> <AWS_REGION>}"
AWS_REGION="${3:-ap-south-1}"
APP_DIR="/opt/microservices"

cd "${APP_DIR}"

# Preserve current running tag as .previous_tag for rollback
if [ -f .current_tag ]; then
  CURRENT_TAG=$(cat .current_tag)
  if [ "${CURRENT_TAG}" != "${IMAGE_TAG}" ]; then
    echo "${CURRENT_TAG}" > .previous_tag
  fi
fi

# Authenticate EC2 host to Amazon ECR via its IAM Instance Role
aws ecr get-login-password --region "${AWS_REGION}" | docker login --username AWS --password-stdin "${ECR_REGISTRY}"

cat > .env <<EOF
AWS_REGION=${AWS_REGION}
ECR_REGISTRY=${ECR_REGISTRY}
PROJECT_NAME=microservices-cicd
IMAGE_TAG=${IMAGE_TAG}
ENV=production
EOF

echo "${IMAGE_TAG}" > .current_tag

docker compose -f docker-compose.prod.yml pull user-service product-service order-service
docker compose -f docker-compose.prod.yml up -d --remove-orphans

# Clean dangling images to protect EC2 disk space
docker image prune -f >/dev/null 2>&1 || true

echo "Deployment complete for IMAGE_TAG=${IMAGE_TAG}"
docker compose -f docker-compose.prod.yml ps
