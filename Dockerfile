# Parameterized production Dockerfile for User, Product, and Order microservices
FROM python:3.9-slim

ARG SERVICE_NAME
ARG HEALTH_PATH=/

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    SERVICE_NAME=${SERVICE_NAME} \
    HEALTH_PATH=${HEALTH_PATH}

WORKDIR /app

# Install service dependencies
COPY ${SERVICE_NAME}/requirements.txt /app/requirements.txt
RUN pip install --no-cache-dir -r /app/requirements.txt

# Copy service application and any supplied tests
COPY ${SERVICE_NAME}/ /app/

# Create non-root runtime user and log directory
RUN useradd --create-home --shell /bin/bash appuser \
    && mkdir -p /var/log/service \
    && chown -R appuser:appuser /app /var/log/service

USER appuser

EXPOSE 5000

HEALTHCHECK --interval=15s --timeout=5s --start-period=10s --retries=3 \
    CMD python -c "import os, urllib.request; urllib.request.urlopen('http://127.0.0.1:5000' + os.environ['HEALTH_PATH'], timeout=3)" || exit 1

CMD ["python", "app.py"]
