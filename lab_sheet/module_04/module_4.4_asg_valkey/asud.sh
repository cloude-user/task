#!/bin/bash
dnf install -y httpd
T=$(curl -s -X PUT http://169.254.169.254/latest/api/token -H "X-aws-ec2-metadata-token-ttl-seconds: 300")
I=$(curl -s -H "X-aws-ec2-metadata-token: $T" http://169.254.169.254/latest/meta-data/instance-id)
Z=$(curl -s -H "X-aws-ec2-metadata-token: $T" http://169.254.169.254/latest/meta-data/placement/availability-zone)
echo "Served by $I in $Z" > /var/www/html/index.html
echo ok > /var/www/html/health.html
systemctl enable --now httpd
