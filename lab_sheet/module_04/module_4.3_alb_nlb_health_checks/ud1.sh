#!/bin/bash
dnf install -y httpd
mkdir -p /var/www/html/api
echo "Hello from corecompute-lab-lb-web-1" > /var/www/html/index.html
echo "API response from corecompute-lab-lb-web-1" > /var/www/html/api/index.html
echo ok > /var/www/html/health.html
systemctl enable --now httpd
