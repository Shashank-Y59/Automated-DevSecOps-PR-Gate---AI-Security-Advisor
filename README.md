# Automated DevSecOps PR Gate & AI Security Advisor

A hardened three-tier application consisting of an Nginx frontend, a FastAPI backend, and PostgreSQL. The repository includes Kubernetes manifests and a GitHub Actions pull request security gate that combines Gitleaks, Trivy, Checkov, and a Gemini-powered remediation advisor.

## Architecture

```text
Browser
  |
  | HTTP
  v
Nginx frontend (:8080)
  | /api/*
  v
FastAPI backend (:8000)
  | SQL
  v
PostgreSQL
```

| Component | Technology | Purpose |
|---|---|---|
| Frontend | Nginx unprivileged image | Serves the order portal and proxies `/api/*` to the backend |
| Backend | Python 3.12, FastAPI, Uvicorn | Exposes health, metrics, orders, and optional chaos endpoints |
| Database | PostgreSQL | Stores order records initialized by `apps/database/init.sql` |
| IaC | Kubernetes manifest | Runs two replicas of the frontend and backend with hardened pod settings |

## Features

- Order API backed by PostgreSQL
- Prometheus-compatible metrics at `/metrics`
- Health check at `/health`
- Production-mode Swagger, ReDoc, and OpenAPI documentation disabled
- Environment-gated simulated failure at `/chaos/error`
- Security headers for the frontend
- Non-root containers and read-only container filesystems
- Dropped Linux capabilities and RuntimeDefault seccomp profiles
- Pull request findings posted to GitHub step summaries and PR comments

## Backend API

| Method | Path | Description |
|---|---|---|
| `GET` | `/health` | Returns backend health status |
| `GET` | `/metrics` | Returns Prometheus metrics |
| `GET` | `/orders` | Lists orders from PostgreSQL |
| `GET` | `/chaos/error` | Returns a simulated 500 error when `ENABLE_CHAOS=true` |

With the frontend proxy in place, the browser uses `/api/orders` for the orders endpoint.

## Prerequisites

- Docker
- PowerShell (Windows) or Bash (Linux/macOS)
- Kubernetes CLI and cluster access for deployment
- PostgreSQL, or a Kubernetes database deployment, for full application data
- A Gemini API key only for automated AI remediation comments

## Build the Container Images

Run these commands from the repository root:

```powershell
docker build --pull -t backend:local apps/backend
docker build --pull -t frontend:local apps/frontend
```

Both images run with a non-root user. The backend listens on port `8000`; the frontend listens on port `8080`.

## Run Local Security Scans

Windows PowerShell:

```powershell
.\scripts\run_local_scans.ps1
```

Linux or macOS:

```bash
chmod +x scripts/run_local_scans.sh
./scripts/run_local_scans.sh
```

The scripts generate reports in `reports/`:

- `gitleaks.json` - detected secrets
- `trivy-config.json` - high and critical IaC findings
- `results_json.json` - Checkov Kubernetes findings

The local scripts do not build or scan container images. With the Trivy CLI installed, build the images above and scan them separately:

```bash
trivy image --severity HIGH,CRITICAL --ignore-unfixed backend:local
trivy image --severity HIGH,CRITICAL --ignore-unfixed frontend:local
```

## Deploy to Kubernetes

`deploy/k8s-3tier.yaml` defines the frontend and backend deployments, with security contexts, probes, and resource limits. The manifest expects these supporting resources to already exist:

- Namespace `three-tier-app`
- Services `backend-service` and `postgres-service`
- Secret `db-credentials` in the `three-tier-app` namespace
- PostgreSQL database `ordersdb` and database user `appuser`

Example secret creation:

```bash
kubectl create namespace three-tier-app
kubectl create secret generic db-credentials \
  --namespace three-tier-app \
  --from-literal=password='replace-with-a-secure-password'
kubectl apply -f deploy/k8s-3tier.yaml
kubectl -n three-tier-app get pods
```

The database deployment and Kubernetes Services are not included in the manifest. Create or update them before deploying the application.

The backend reads the database password from `/etc/secrets/db/password`, falling back to the `DB_PASSWORD` environment variable when the mounted secret is unavailable.

## Pull Request Security Gate

Pull requests targeting `main` or `master` trigger `.github/workflows/pr-security-gate.yml`.

The workflow:

1. Scans repository secrets with Gitleaks.
2. Scans repository IaC with Trivy configuration checks.
3. Scans `deploy/` Kubernetes resources with Checkov.
4. Builds the backend and frontend images.
5. Scans both images for high and critical vulnerabilities, excluding unfixed findings.
6. Posts or updates one DevSecOps security report comment on the pull request.

The job is configured to block pull requests when Gitleaks, Trivy configuration, image builds, or image scans return failures. The Checkov report is uploaded as a scan result, and scanner findings are also written to the GitHub Actions step summary.

### Gemini Remediation Advisor

To enable AI-generated remediation guidance, add a GitHub Actions repository secret named `GEMINI_API_KEY`.

- The advisor runs only when findings exist.
- Fork pull requests do not receive comments or API-based AI analysis.
- Secret findings and source files containing detected secrets are excluded from AI snippets.
- Scanner decisions remain deterministic and are not overridden by the AI response.

## Repository Layout

```text
.github/workflows/    Pull request security gate
apps/backend/         FastAPI backend and container image
apps/frontend/        Static portal, Nginx config, and container image
apps/database/        PostgreSQL initialization script
deploy/               Kubernetes deployment manifest
scripts/              Local scanner and PR report scripts
```
