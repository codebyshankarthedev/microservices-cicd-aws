# Monitoring, Logging, and Troubleshooting Runbook

## 1. Monitoring Architecture
- **Node Exporter (`node-exporter:9100`)**: Collects EC2 host CPU, memory, disk usage, and network metrics.
- **Blackbox Exporter (`blackbox-exporter:9115`)**: Performs HTTP `200` availability and latency probes against Nginx (`/health`, `/users`, `/products`, `/orders`) and internal service endpoints.
- **Nginx Prometheus Exporter (`nginx-exporter:9113`)**: Scrapes `/nginx_status` for active connections and request throughput.
- **Prometheus (`:9090`)**: Scrapes all targets every 15s and evaluates alert rules (`monitoring/prometheus/alert_rules.yml`).
- **Grafana (`:3000`)**: Auto-provisioned with the Prometheus datasource and `Microservices & AWS Host` dashboard (`monitoring/grafana/dashboards/microservices-overview.json`).

## 2. Log Inspection Commands
```bash
# Container logs (all or specific service)
docker compose -f docker-compose.prod.yml logs -f --tail=100
docker compose -f docker-compose.prod.yml logs -f user-service
docker compose -f docker-compose.prod.yml logs -f nginx

# Container resource usage & health state
docker ps --format "table {{.Names}}\t{{.Status}}\t{{.RunningFor}}"
docker stats --no-stream

# Linux host logs and system health on EC2
sudo journalctl -u docker --since "30 minutes ago"
df -h
free -m
top -b -n 1 | head -n 20
```

## 3. Simulated Failure & Root Cause Analysis
*(Updated during live failure simulation verification)*

### Scenario: Unavailable Microservice Container (`product-service` outage)
1. **Failure Injection:** Stop `product-service` (`docker stop product-service`) to simulate an unexpected container crash.
2. **Detection (Monitoring & Logs):**
   - HTTP requests to `GET /products` through Nginx return `502 Bad Gateway`.
   - Prometheus Blackbox probe `probe_success{instance="http://nginx/products"}` drops from `1` to `0`, firing `MicroserviceEndpointDown` in Prometheus Alerts.
   - Grafana `Product Service (/products)` panel turns **RED (DOWN)**.
   - Nginx error log (`docker logs nginx-gateway`) records: `connect() failed (111: Connection refused) while connecting to upstream, upstream: "http://172.x.x.x:5000/products"` (or DNS resolution failure for `product-service`).
3. **Root Cause Identification:** `docker compose ps -a` shows `product-service` in `Exited` state while `user-service`, `order-service`, and `nginx-gateway` remain healthy.
4. **Recovery:**
   - Restart service via Compose (`docker compose up -d product-service` or `docker start product-service`).
   - Verify container `healthy` status (`docker inspect --format='{{.State.Health.Status}}' product-service`).
   - Verify `GET /products` returns `HTTP 200`, Prometheus `probe_success` returns to `1`, and Grafana panel turns **GREEN (UP)**.
