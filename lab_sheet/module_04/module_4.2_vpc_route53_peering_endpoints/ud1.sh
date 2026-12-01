#!/bin/bash
dnf install -y httpd
echo "Hello from corecompute-lab-web-1" > /var/www/html/index.html
systemctl enable --now httpd
