#!/bin/bash
dnf install -y httpd
echo "<h1>Served by $(hostname -f)</h1>" > /var/www/html/index.html
systemctl enable --now httpd
