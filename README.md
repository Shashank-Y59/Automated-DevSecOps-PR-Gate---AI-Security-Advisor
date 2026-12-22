# Automated DevSecOps PR Gate & AI Security Advisor

A hardened three-tier application built with Nginx, FastAPI, and PostgreSQL. The repository includes Kubernetes manifests, Kyverno and Falco policies, and a GitHub Actions security gate using Gitleaks, Trivy, Checkov, Semgrep, CycloneDX SBOMs, and optional Gemini remediation guidance.

## Table of Contents

- [Architecture](#architecture)
- [Features](#features)
- [API](#api)
- [Build the Images](#build-the-images)
- [Run Security Scans](#run-security-scans)
- [Deploy to Kubernetes](#deploy-to-kubernetes)
- [Pull Request Security Gate](#pull-request-security-gate)
- [Supply Chain Verification](#supply-chain-verification)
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
| Backend | Python 3.12, FastAPI, Uvicorn | Provides health, metrics, orders, and chaos endpoints |
| Database | PostgreSQL 16 Alpine | Stores orders with a persistent `1Gi` volume |
| Kubernetes | Deployments, StatefulSet, Services, NetworkPolicies | Runs and isolates the application |
| Admission policy | Kyverno | Enforces workload security, resources, and signed images |
| Runtime policy | Falco | Detects shell execution and unexpected network connections |
| Security gate | GitHub Actions | Blocks unsafe pull requests and signs release images |

## Features

- PostgreSQL-backed order API
- Prometheus metrics at `/metrics`
- Separate process liveness and database readiness checks
- Swagger, ReDoc, and OpenAPI disabled when `ENV=production`
- Optional chaos endpoint controlled by `ENABLE_CHAOS`
- Security headers and hidden Nginx server version
- Non-root containers with read-only root filesystems
- Dropped Linux capabilities and RuntimeDefault seccomp profiles
- SHA-256 digest-pinned workload images
- NetworkPolicies for frontend, backend, and PostgreSQL traffic
- Kyverno and Falco policy rules
- CycloneDX SBOM generation
- Keyless Cosign signing through GitHub OIDC

## API

| Method | Application path | Frontend path | Description |
|---|---|---|---|
| `GET` | `/live` | - | Verifies that the backend process is running |
| `GET` | `/health` | - | Verifies the PostgreSQL connection |
| `GET` | `/metrics` | - | Returns Prometheus metrics |
| `GET` | `/orders` | `/api/orders` | Lists orders in the database |
| `POST` | `/chaos/error` | `/api/chaos/error` | Returns `500` when `ENABLE_CHAOS=true` |

The backend reads the PostgreSQL password from `/etc/secrets/db/password` when mounted and falls back to `DB_PASSWORD`.

## Prerequisites

- Docker with Buildx
- PowerShell on Windows or Bash on Linux/macOS
- `kubectl` and access to a Kubernetes cluster
- Trivy CLI for optional standalone image scans
- A Gemini API key for optional AI remediation comments

## Build the Images

Run from the repository root:

```powershell
docker build --pull --provenance=false -t backend:local apps/backend
docker build --pull --provenance=false -t frontend:local apps/frontend
```

The backend listens on port `8000` and runs as UID `10001`. The frontend listens on port `8080` and runs with the Nginx unprivileged configuration.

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

The local scripts create reports under `reports/`:

- `gitleaks.json`: secret scan findings
- `trivy-config.json`: high and critical IaC findings
- `results_json.json`: Checkov Kubernetes findings

The local scripts do not build or scan container images. After building both images, scan them with Trivy:

```bash
trivy image --severity HIGH,CRITICAL --ignore-unfixed backend:local
trivy image --severity HIGH,CRITICAL --ignore-unfixed frontend:local
```

## Deploy to Kubernetes

Create the required database secret and initialization ConfigMap:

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

The manifest includes:

- Two frontend replicas and two backend replicas
- One PostgreSQL replica with `1Gi` persistent storage
- Frontend, backend, and PostgreSQL Services
- NetworkPolicies restricting pod traffic
- Digest-pinned images and `imagePullPolicy: Always`
- Resource limits and hardening security contexts

The database initialization script runs when PostgreSQL initializes a new data volume.

### Policy Validation

The YAML files under `policies/` define:

- Kyverno resource-limit enforcement
- Kyverno privileged-container and escalation restrictions
- Kyverno signed-image verification
- Falco shell-execution and unexpected-egress rules

Apply the policies with the appropriate Kyverno and Falco installations. These files do not require a live cluster for static inspection.

### Verification

Forward the frontend Service and open it locally:

```bash
kubectl -n three-tier-app port-forward service/frontend-service 8080:8080
```

Visit `http://localhost:8080`.

## Pull Request Security Gate

Pull requests and pushes targeting `main` or `master` trigger `.github/workflows/pr-security-gate.yml`.

The workflow:

1. Scans repository secrets with Gitleaks.
2. Scans configuration for high and critical findings with Trivy.
3. Scans the Kubernetes manifest with Checkov.
4. Runs Semgrep against the FastAPI backend.
5. Builds the backend and frontend images.
6. Scans both images for high and critical vulnerabilities.
7. Ignores unfixed vulnerabilities in image scans.
8. Generates CycloneDX SBOMs for both images.
9. Posts or updates a DevSecOps report on pull requests.
10. Blocks pull requests when a required deterministic check fails.

### Example Pull Request Security Report

When a test `.env` file containing an API key is committed, the `github-actions` bot can post a report similar to the following:

> ❌ **Security gate: not passed**
>
> | Scan | Result | Findings |
> |---|---|---|
> | Gitleaks | failed | 1 |
> | Trivy config | passed | 0 |
> | Checkov | passed | 0 |
> | Backend SAST | passed | 0 |
> | Backend image | passed | 0 |
> | Frontend image | passed | 0 |
> | SBOM | passed | 0 |
>
> #### Gitleaks Findings
>
> | ID | Location | Problem |
> |---|---|---|
> | `generic-api-key` | `scripts/dummy_secret_test.env:1` | Possible secret |

### Gemini Remediation Advisor

Add `GEMINI_API_KEY` as a repository secret to enable remediation guidance powered by `gemini-3.5-flash-lite`.

- Advisor output is attempted only when findings exist.
- Fork pull requests do not receive AI analysis or PR comments.
- Detected secret files and raw secret values are excluded from AI context.
- Scanner results remain authoritative and are never overridden by AI advice.

## Supply Chain Verification

On a push to `main` or `master`, the workflow:

- Builds both images with provenance disabled.
- Pushes tagged images to GHCR using the commit SHA.
- Resolves the immutable repository digests.
- Uses GitHub OIDC to request a short-lived keyless signing identity.
- Signs both image digests with Cosign.

No private signing key is stored in the repository or GitHub Actions secrets.

## Repository Layout

```text
.github/workflows/    Pull request gate and release signing
apps/backend/         FastAPI backend and container image
apps/frontend/        Static portal, Nginx configuration, and container image
apps/database/        PostgreSQL initialization script
deploy/               Kubernetes deployment manifest
policies/             Kyverno and Falco policy rules
reports/              Generated scan reports
scripts/              Local scanner and PR report scripts
```
