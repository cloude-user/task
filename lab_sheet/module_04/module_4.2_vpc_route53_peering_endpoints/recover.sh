#!/bin/bash
# Source this file if your EC2 Instance Connect session disconnects:
#   source recover.sh

export AWS_DEFAULT_REGION=us-east-1
export AWS_PAGER=""
export ACC=$(aws sts get-caller-identity --query Account --output text)

T(){ echo "ResourceType=$1,Tags=[{Key=Name,Value=$2}]"; }

VA=$(aws ec2 describe-vpcs --filters "Name=tag:Name,Values=corecompute-lab-vpc-a" --query "Vpcs[0].VpcId" --output text)
VB=$(aws ec2 describe-vpcs --filters "Name=tag:Name,Values=corecompute-lab-vpc-b" --query "Vpcs[0].VpcId" --output text)
SA=$(aws ec2 describe-subnets --filters "Name=tag:Name,Values=corecompute-lab-subnet-a-public" --query "Subnets[0].SubnetId" --output text)
SB=$(aws ec2 describe-subnets --filters "Name=tag:Name,Values=corecompute-lab-subnet-b-private" --query "Subnets[0].SubnetId" --output text)
IGW=$(aws ec2 describe-internet-gateways --filters "Name=tag:Name,Values=corecompute-lab-igw-a" --query "InternetGateways[0].InternetGatewayId" --output text)
RA=$(aws ec2 describe-route-tables --filters "Name=tag:Name,Values=corecompute-lab-rt-a-public" --query "RouteTables[0].RouteTableId" --output text)
RB=$(aws ec2 describe-route-tables --filters "Name=tag:Name,Values=corecompute-lab-rt-b-private" --query "RouteTables[0].RouteTableId" --output text)
SGA=$(aws ec2 describe-security-groups --filters "Name=group-name,Values=corecompute-lab-net-sg-a" --query "SecurityGroups[0].GroupId" --output text)
SGB=$(aws ec2 describe-security-groups --filters "Name=group-name,Values=corecompute-lab-net-sg-b" --query "SecurityGroups[0].GroupId" --output text)
EPSG=$(aws ec2 describe-security-groups --filters "Name=group-name,Values=corecompute-lab-endpoint-sg" --query "SecurityGroups[0].GroupId" --output text)

W1=$(aws ec2 describe-instances --filters "Name=tag:Name,Values=corecompute-lab-web-1" "Name=instance-state-name,Values=pending,running,stopping,stopped" --query "Reservations[0].Instances[0].InstanceId" --output text)
W2=$(aws ec2 describe-instances --filters "Name=tag:Name,Values=corecompute-lab-web-2" "Name=instance-state-name,Values=pending,running,stopping,stopped" --query "Reservations[0].Instances[0].InstanceId" --output text)
APPB=$(aws ec2 describe-instances --filters "Name=tag:Name,Values=corecompute-lab-app-b" "Name=instance-state-name,Values=pending,running,stopping,stopped" --query "Reservations[0].Instances[0].InstanceId" --output text)

IP1=$(aws ec2 describe-instances --instance-ids $W1 --query "Reservations[0].Instances[0].PrivateIpAddress" --output text 2>/dev/null)
IP2=$(aws ec2 describe-instances --instance-ids $W2 --query "Reservations[0].Instances[0].PrivateIpAddress" --output text 2>/dev/null)
APPB_IP=$(aws ec2 describe-instances --instance-ids $APPB --query "Reservations[0].Instances[0].PrivateIpAddress" --output text 2>/dev/null)

ZONE=$(aws route53 list-hosted-zones-by-name --dns-name corecompute-lab.internal --query "HostedZones[0].Id" --output text 2>/dev/null | cut -d/ -f3)
HC=$(aws route53 list-health-checks --query "HealthChecks[?HealthCheckConfig.AlarmIdentifier.Name=='corecompute-lab-primary-down'].Id | [0]" --output text 2>/dev/null)
PC=$(aws ec2 describe-vpc-peering-connections --filters "Name=tag:Name,Values=corecompute-lab-peer-a-b" "Name=status-code,Values=active,pending-acceptance" --query "VpcPeeringConnections[0].VpcPeeringConnectionId" --output text 2>/dev/null)
NIP=$(aws ec2 describe-network-insights-paths --filters "Name=tag:Name,Values=corecompute-lab-path-web1-to-appb" --query "NetworkInsightsPaths[0].NetworkInsightsPathId" --output text 2>/dev/null)

echo "Recovered: VA=$VA VB=$VB W1=$W1 ($IP1) W2=$W2 ($IP2) APPB=$APPB ($APPB_IP) ZONE=$ZONE PC=$PC NIP=$NIP"
