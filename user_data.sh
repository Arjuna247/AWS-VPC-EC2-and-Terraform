#!/bin/bash
# Runs once, as root, on the instance's first boot. Output: /var/log/cloud-init-output.log
set -euxo pipefail

dnf install -y nginx

# Read instance metadata using IMDSv2 (token first, then the request)
TOKEN=$(curl -sS -X PUT "http://169.254.169.254/latest/api/token" \
  -H "X-aws-ec2-metadata-token-ttl-seconds: 300")
md() {
  curl -sS -H "X-aws-ec2-metadata-token: ${TOKEN}" \
    "http://169.254.169.254/latest/meta-data/$1"
}

INSTANCE_ID=$(md instance-id)
INSTANCE_TYPE=$(md instance-type)
AZ=$(md placement/availability-zone)
PRIVATE_IP=$(md local-ipv4)
BUILT_AT=$(date -u +"%Y-%m-%d %H:%M UTC")

cat > /usr/share/nginx/html/index.html <<EOF
<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <title>CCP Web Tier</title>
  <style>
    body { font-family: system-ui, sans-serif; max-width: 640px; margin: 48px auto; padding: 0 16px; color: #1f2937; }
    h1 { font-size: 1.6rem; }
    table { border-collapse: collapse; width: 100%; }
    td { border-bottom: 1px solid #e5e7eb; padding: 8px 4px; }
    td:first-child { color: #6b7280; width: 40%; }
  </style>
</head>
<body>
  <h1>Served from a custom VPC on AWS</h1>
  <p>Provisioned with Terraform. No SSH, no key pair, IMDSv2 only.</p>
  <table>
    <tr><td>Instance ID</td><td>${INSTANCE_ID}</td></tr>
    <tr><td>Instance type</td><td>${INSTANCE_TYPE}</td></tr>
    <tr><td>Availability Zone</td><td>${AZ}</td></tr>
    <tr><td>Private IP</td><td>${PRIVATE_IP}</td></tr>
    <tr><td>Built at</td><td>${BUILT_AT}</td></tr>
  </table>
</body>
</html>
EOF

systemctl enable --now nginx
