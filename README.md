# Automated DevSecOps PR Gate & AI Security Advisor

A hardened three-tier application built with Nginx, FastAPI, and PostgreSQL. The project also contains Kubernetes deployment assets and a GitHub Actions pull request gate that uses Gitleaks, Trivy, Checkov, and an optional Gemini remediation advisor.

## Table of Contents

- [Architecture](#architecture)
- [Features](#features)
- [API](#api)
- [Build the Images](#build-the-images)
- [Run Security Scans](#run-security-scans)
- [Deploy to Kubernetes](#deploy-to-kubernetes)
- [Pull Request Security Gate](#pull-request-security-gate)
- [Repository Layout](#repository-layout)

## Architecture

```text
Browser
   |
   | HTTP :8080
   v
Nginx frontend
   |
   | /api/* -> http://backend-service:8000
   v
FastAPI backend
   |
   | PostgreSQL protocol :5432
   v
PostgreSQL StatefulSet
```

| Component | Technology | Purpose |
|---|---|---|
| Frontend | Nginx unprivileged image | Serves the order portal and proxies `/api/*` requests |
| Backend | Python 3.12, FastAPI, Uvicorn | Provides health, metrics, order, and chaos endpoints |
| Database | PostgreSQL 16 | Stores orders through a persistent `1Gi` volume |
| Kubernetes | Deployments, StatefulSet, Services, NetworkPolicies | Runs and isolates the application |
| Security gate | GitHub Actions | Blocks pull requests with secret, IaC, build, or image findings |

## Features

- PostgreSQL-backed order API
- Prometheus metrics at `/metrics`
- Separate process liveness and database readiness checks
- Swagger, ReDoc, and OpenAPI disabled when `ENV=production`
- Optional chaos endpoint controlled by `ENABLE_CHAOS`
- Security headers and hidden Nginx server version
- Non-root containers with read-only root filesystems
- Dropped Linux capabilities and RuntimeDefault seccomp profiles
- NetworkPolicies for frontend, backend, and PostgreSQL traffic
- Persistent PostgreSQL storage
- Pull request comments and GitHub Actions step summaries

## API

| Method | Application path | Frontend path | Description |
|---|---|---|---|
| `GET` | `/live` | - | Verifies that the backend process is running |
| `GET` | `/health` | - | Verifies the PostgreSQL connection |
| `GET` | `/metrics` | - | Returns Prometheus metrics |
| `GET` | `/orders` | `/api/orders` | Lists orders in the database |
| `POST` | `/chaos/error` | `/api/chaos/error` | Returns `500` only when `ENABLE_CHAOS=true` |

The backend reads the PostgreSQL password from `/etc/secrets/db/password` when the secret is mounted and falls back to `DB_PASSWORD`.

## Prerequisites

- Docker
- PowerShell on Windows or Bash on Linux/macOS
- `kubectl` and access to a Kubernetes cluster
- Trivy CLI for optional standalone image scans
- A Gemini API key only if AI remediation comments are enabled

## Build the Images

Run from the repository root:

```powershell
docker build --pull -t backend:local apps/backend
docker build --pull -t frontend:local apps/frontend
```

The backend listens on port `8000` and runs as UID `10001`. The frontend image declares UID `101`, while the Kubernetes pod security context runs it as UID `10001`.

## Run Security Scans

### Windows

```powershell
.\scripts\run_local_scans.ps1
```

### Linux or macOS

```bash
chmod +x scripts/run_local_scans.sh
./scripts/run_local_scans.sh
```

The scripts generate these reports under `reports/`:

- `gitleaks.json`: secret scan findings
- `trivy-config.json`: high and critical IaC findings
- `results_json.json`: Checkov Kubernetes findings

The local scripts do not build or scan the container images. After building both images, scan them with Trivy:

```bash
trivy image --severity HIGH,CRITICAL --ignore-unfixed backend:local
trivy image --severity HIGH,CRITICAL --ignore-unfixed frontend:local
```

## Deploy to Kubernetes

The manifest deploys the namespace, frontend and backend Deployments, PostgreSQL StatefulSet, Services, and NetworkPolicies.

Create the required database secret and initialization ConfigMap first:

```bash
kubectl create namespace three-tier-app

kubectl create secret generic db-credentials \
  --namespace three-tier-app \
  --from-literal=password='replace-with-a-secure-password'

kubectl create configmap db-init \
  --namespace three-tier-app \
  --from-file=init.sql=apps/database/init.sql

kubectl apply -f deploy/k8s-3tier.yaml
kubectl -n three-tier-app get pods,svc
```

The database initialization script runs when PostgreSQL initializes a new data volume.

### Resource Summary

- Two frontend replicas
- Two backend replicas
- One PostgreSQL replica
- Frontend Service on port `8080`
- Backend Service on port `8000`
- PostgreSQL Service on port `5432`
- `1Gi` persistent storage for PostgreSQL

The Kubernetes manifest currently uses the backend and frontend images published under `ghcr.io/shashank-y59`. The backend chaos endpoint is disabled in the manifest.

### Verification

Forward the frontend Service and open it locally:

```bash
kubectl -n three-tier-app port-forward service/frontend-service 8080:8080
```

Then visit `http://localhost:8080`.

## Pull Request Security Gate

Pull requests targeting `main` or `master` trigger `.github/workflows/pr-security-gate.yml`.

The workflow:

1. Scans repository secrets with Gitleaks.
2. Scans repository configuration with Trivy.
3. Scans the Kubernetes manifest with Checkov.
4. Builds backend and frontend images.
5. Scans both images for high and critical vulnerabilities.
6. Ignores unfixed vulnerabilities in image scans.
7. Posts or updates a DevSecOps report on the pull request.
8. Blocks the pull request when a required deterministic check fails.

Checkov skips `CKV_K8S_43` and `CKV_K8S_15`. Trivy and Gitleaks reports are written to `reports/` during the workflow.

### Gemini Remediation Advisor

Add `GEMINI_API_KEY` as a repository secret to enable AI-generated remediation guidance.

- Advisor output is attempted only when findings exist.
- Fork pull requests do not receive AI analysis or PR comments.
- Detected secret files and raw secret values are excluded from AI context.
- Scanner results remain authoritative; AI advice does not override the gate.

### Example Pull Request Security Report

When a scan fails, for example after a test `.env` file containing an API key is committed, the `github-actions` bot posts a structured status table and finding breakdown directly on the pull request.

> ❌ **Security gate: not passed**
>
> | Scan | Result | Findings |
> |---|---|---|
> | Gitleaks | failed | 1 |
> | Trivy config | passed | 0 |
> | Checkov | passed | 0 |
> | Backend image | passed | 0 |
> | Frontend image | passed | 0 |
>
> #### Gitleaks Findings
>
> | ID | Location | Problem |
> |---|---|---|
> | `generic-api-key` | `scripts/dummy_secret_test.env:1` | Possible secret |

When configured, the report can also include Gemini-generated risk explanations and remediation guidance.

## Repository Layout

```text
.github/workflows/    Pull request security gate
apps/backend/         FastAPI backend and container image
apps/frontend/        Static portal, Nginx configuration, and container image
apps/database/        PostgreSQL initialization script
deploy/               Kubernetes deployment manifest
scripts/              Local scanner and PR report scripts
```
