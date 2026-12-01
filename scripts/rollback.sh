#!/bin/bash
set -euo pipefail

ECR_REGISTRY="${1:?Usage: rollback.sh <ECR_REGISTRY> [AWS_REGION] [TARGET_TAG]}"
AWS_REGION="${2:-ap-south-1}"
TARGET_TAG="${3:-}"
APP_DIR="/opt/microservices"

cd "${APP_DIR}"

if [ -z "${TARGET_TAG}" ]; then
  if [ ! -f .previous_tag ]; then
    echo "ERROR: No .previous_tag file found and no TARGET_TAG provided."
    exit 1
  fi
  TARGET_TAG=$(cat .previous_tag)
fi

echo "Rolling back microservices stack to IMAGE_TAG=${TARGET_TAG}..."

aws ecr get-login-password --region "${AWS_REGION}" | docker login --username AWS --password-stdin "${ECR_REGISTRY}"

cat > .env <<EOF
AWS_REGION=${AWS_REGION}
ECR_REGISTRY=${ECR_REGISTRY}
PROJECT_NAME=microservices-cicd
IMAGE_TAG=${TARGET_TAG}
ENV=production
EOF

echo "${TARGET_TAG}" > .current_tag

docker compose -f docker-compose.prod.yml pull user-service product-service order-service
docker compose -f docker-compose.prod.yml up -d --remove-orphans

echo "Rollback complete. Running status:"
docker compose -f docker-compose.prod.yml ps
