# Automated DevSecOps PR Gate & AI Security Advisor

A hardened 3-tier cloud-native application (`Frontend` + `Backend` + `PostgreSQL`) protected by an automated Pull Request DevSecOps gate using **Gitleaks**, **Trivy**, **Checkov**, and a **Gemini-powered AI Remediation Advisor**.

## Security Controls Implemented
- **Container Hardening**: Non-root execution (`UID 10001`), stripped build tools (`setuptools`, `wheel`) to eliminate `CVE-2025-47273`, and unprivileged Nginx (`port 8080`).
- **Kubernetes Pod Security**: `readOnlyRootFilesystem: true`, `allowPrivilegeEscalation: false`, `capabilities.drop: ["ALL"]`, `RuntimeDefault` seccomp profiles, `automountServiceAccountToken: false`, and strict resource quotas.
- **Web & API Defense**: Strict HTTP security headers (`CSP`, `X-Frame-Options`, `X-Content-Type-Options`, `Referrer-Policy`), disabled Swagger UI in production, and environment-gated chaos endpoints.
- **Automated PR Security Gate**: Blocks insecure PRs on secrets, IaC misconfigurations, or `HIGH`/`CRITICAL` container CVEs and posts actionable remediation guidance directly on the PR.

## Local Security Validation
```powershell
.\scripts\run_local_scans.ps1
```
