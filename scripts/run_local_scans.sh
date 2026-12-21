#!/usr/bin/env bash
set -euo pipefail
mkdir -p reports

docker run --rm -v "$(pwd):/repo" zricethezav/gitleaks:v8.21.2 detect --source="/repo" --report-format="json" --report-path="/repo/reports/gitleaks.json" --exit-code 0
docker run --rm -v "$(pwd):/repo" aquasec/trivy:0.58.1 config /repo --severity HIGH,CRITICAL --format json --output /repo/reports/trivy-config.json
docker run --rm -v "$(pwd):/repo" bridgecrew/checkov:3.2.340 -d /repo/deploy --framework kubernetes --output cli --output json --output-file-path /repo/reports

echo "Done! Reports saved in ./reports/"
