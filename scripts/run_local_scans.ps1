New-Item -ItemType Directory -Force -Path reports | Out-Null

Write-Host "Running Gitleaks..."
docker run --rm -v "${PWD}:/repo" zricethezav/gitleaks:v8.21.2 detect --source="/repo" --report-format="json" --report-path="/repo/reports/gitleaks.json" --exit-code 0

Write-Host "Running Trivy Config Scan..."
docker run --rm -v "${PWD}:/repo" aquasec/trivy:0.58.1 config /repo --severity HIGH,CRITICAL --format json --output /repo/reports/trivy-config.json

Write-Host "Running Checkov IaC Scan..."
docker run --rm -v "${PWD}:/repo" bridgecrew/checkov:3.2.340 -d /repo/deploy --framework kubernetes --output cli --output json --output-file-path /repo/reports

Write-Host "Done! Reports saved in .\reports\"
