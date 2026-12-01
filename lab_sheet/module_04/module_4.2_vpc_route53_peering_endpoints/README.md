# Module 4.2 (M4-T2): VPCs, Route 53 Private Zone, Peering, Endpoints & Reachability Analyzer

**Region:** `us-east-1` (N. Virginia)  
**Cost Warning:** Three `t3.micro` servers, three interface endpoints (`ssm`, `ssmmessages`, `ec2messages`), one Route 53 hosted zone + health check, and four Reachability Analyzer runs cost well under \$1 if cleaned up the same day. **Always run Lab 7 (Clean Up) before logging out.**

---

## 🛠️ Step 0: EC2 Workspace Setup & Repository Clone

```bash
git clone -b module/6 https://github.com/cloude-user/task.git
cd ~/task/lab_sheet/module_4/module_4.2_vpc_route53_peering_endpoints

export AWS_DEFAULT_REGION=us-east-1
export AWS_PAGER=""
export ACC=$(aws sts get-caller-identity --query Account --output text)
echo "Account=$ACC"
```

> [!TIP]
> **Session Disconnected?** Reconnect to `ec2-cli`, `cd` back into `module_4.2_vpc_route53_peering_endpoints`, and run `source recover.sh` to reload all variables!

---

## Lab 1: Build the Baseline (2 VPCs, 3 Servers, Role)

### 1. Create VPCs, IGW, Subnets, Route Tables & Security Groups
```bash
T(){ echo "ResourceType=$1,Tags=[{Key=Name,Value=$2}]"; }

VA=$(aws ec2 create-vpc --cidr-block 10.10.0.0/16 --tag-specifications "$(T vpc corecompute-lab-vpc-a)" --query Vpc.VpcId --output text)
VB=$(aws ec2 create-vpc --cidr-block 10.20.0.0/16 --tag-specifications "$(T vpc corecompute-lab-vpc-b)" --query Vpc.VpcId --output text)
for v in $VA $VB; do aws ec2 modify-vpc-attribute --vpc-id $v --enable-dns-hostnames; done

IGW=$(aws ec2 create-internet-gateway --tag-specifications "$(T internet-gateway corecompute-lab-igw-a)" --query InternetGateway.InternetGatewayId --output text)
aws ec2 attach-internet-gateway --internet-gateway-id $IGW --vpc-id $VA

SA=$(aws ec2 create-subnet --vpc-id $VA --cidr-block 10.10.1.0/24 --availability-zone us-east-1a --tag-specifications "$(T subnet corecompute-lab-subnet-a-public)" --query Subnet.SubnetId --output text)
aws ec2 modify-subnet-attribute --subnet-id $SA --map-public-ip-on-launch
SB=$(aws ec2 create-subnet --vpc-id $VB --cidr-block 10.20.1.0/24 --availability-zone us-east-1a --tag-specifications "$(T subnet corecompute-lab-subnet-b-private)" --query Subnet.SubnetId --output text)

RA=$(aws ec2 create-route-table --vpc-id $VA --tag-specifications "$(T route-table corecompute-lab-rt-a-public)" --query RouteTable.RouteTableId --output text)
aws ec2 create-route --route-table-id $RA --destination-cidr-block 0.0.0.0/0 --gateway-id $IGW
aws ec2 associate-route-table --route-table-id $RA --subnet-id $SA

RB=$(aws ec2 create-route-table --vpc-id $VB --tag-specifications "$(T route-table corecompute-lab-rt-b-private)" --query RouteTable.RouteTableId --output text)
aws ec2 associate-route-table --route-table-id $RB --subnet-id $SB

SGA=$(aws ec2 create-security-group --group-name corecompute-lab-net-sg-a --description "Web servers in VPC A" --vpc-id $VA --tag-specifications "$(T security-group corecompute-lab-net-sg-a)" --query GroupId --output text)
aws ec2 authorize-security-group-ingress --group-id $SGA --ip-permissions "IpProtocol=tcp,FromPort=80,ToPort=80,IpRanges=[{CidrIp=10.10.0.0/16}]" "IpProtocol=icmp,FromPort=-1,ToPort=-1,IpRanges=[{CidrIp=10.20.0.0/16}]"

SGB=$(aws ec2 create-security-group --group-name corecompute-lab-net-sg-b --description "App server in VPC B" --vpc-id $VB --tag-specifications "$(T security-group corecompute-lab-net-sg-b)" --query GroupId --output text)
aws ec2 authorize-security-group-ingress --group-id $SGB --ip-permissions "IpProtocol=icmp,FromPort=-1,ToPort=-1,IpRanges=[{CidrIp=10.10.0.0/16}]"

aws ec2 describe-vpcs --filters "Name=tag:Name,Values=corecompute-lab-*" --query "Vpcs[].[Tags[?Key=='Name']|[0].Value,VpcId,CidrBlock]" --output text
```

### 2. Create IAM Role (`trust.json` is in this folder) & Launch 3 Servers
```bash
aws iam create-role --role-name corecompute-lab-net-ec2-role --assume-role-policy-document file://trust.json
aws iam attach-role-policy --role-name corecompute-lab-net-ec2-role --policy-arn arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore
aws iam attach-role-policy --role-name corecompute-lab-net-ec2-role --policy-arn arn:aws:iam::aws:policy/AmazonS3ReadOnlyAccess
aws iam create-instance-profile --instance-profile-name corecompute-lab-net-ec2-role
aws iam add-role-to-instance-profile --instance-profile-name corecompute-lab-net-ec2-role --role-name corecompute-lab-net-ec2-role

sleep 15
AMI=$(aws ssm get-parameter --name /aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64 --query Parameter.Value --output text)
W1=$(aws ec2 run-instances --image-id $AMI --instance-type t3.micro --subnet-id $SA --security-group-ids $SGA --iam-instance-profile Name=corecompute-lab-net-ec2-role --associate-public-ip-address --user-data file://ud1.sh --tag-specifications "$(T instance corecompute-lab-web-1)" --query "Instances[0].InstanceId" --output text)
W2=$(aws ec2 run-instances --image-id $AMI --instance-type t3.micro --subnet-id $SA --security-group-ids $SGA --iam-instance-profile Name=corecompute-lab-net-ec2-role --associate-public-ip-address --user-data file://ud2.sh --tag-specifications "$(T instance corecompute-lab-web-2)" --query "Instances[0].InstanceId" --output text)
APPB=$(aws ec2 run-instances --image-id $AMI --instance-type t3.micro --subnet-id $SB --security-group-ids $SGB --iam-instance-profile Name=corecompute-lab-net-ec2-role --no-associate-public-ip-address --tag-specifications "$(T instance corecompute-lab-app-b)" --query "Instances[0].InstanceId" --output text)

aws ec2 wait instance-running --instance-ids $W1 $W2 $APPB
aws ec2 describe-instances --filters "Name=tag:Name,Values=corecompute-lab-*" "Name=instance-state-name,Values=running" --query "Reservations[].Instances[].[Tags[?Key=='Name']|[0].Value,PrivateIpAddress]" --output text
```

---

## Lab 2: Route 53 Private Zone, Weighted & Failover Records

### 1. Create Private Hosted Zone (`corecompute-lab.internal` associated with VPC A)
```bash
ZONE=$(aws route53 create-hosted-zone --name corecompute-lab.internal \
  --vpc VPCRegion=us-east-1,VPCId=$VA \
  --caller-reference "corecompute-lab-zone-$(date +%s)" \
  --hosted-zone-config Comment="M4-T2 private zone",PrivateZone=true \
  --query "HostedZone.Id" --output text | cut -d/ -f3)
echo "ZONE=$ZONE"
```

### 2. Create CloudWatch Alarm, Health Check, Weighted & Failover Records
```bash
IP1=$(aws ec2 describe-instances --instance-ids $W1 --query "Reservations[0].Instances[0].PrivateIpAddress" --output text)
IP2=$(aws ec2 describe-instances --instance-ids $W2 --query "Reservations[0].Instances[0].PrivateIpAddress" --output text)

aws cloudwatch put-metric-alarm --alarm-name corecompute-lab-primary-down --namespace AWS/EC2 --metric-name StatusCheckFailed --dimensions Name=InstanceId,Value=$W1 --statistic Maximum --period 60 --evaluation-periods 1 --threshold 1 --comparison-operator GreaterThanOrEqualToThreshold
HC=$(aws route53 create-health-check --caller-reference "corecompute-lab-hc-$(date +%s)" --health-check-config '{"Type":"CLOUDWATCH_METRIC","AlarmIdentifier":{"Region":"us-east-1","Name":"corecompute-lab-primary-down"},"InsufficientDataHealthStatus":"LastKnownStatus"}' --query "HealthCheck.Id" --output text)
aws route53 change-tags-for-resource --resource-type healthcheck --resource-id $HC --add-tags Key=Name,Value=corecompute-lab-hc-primary

cat > rec.json <<EOF
{"Changes":[
{"Action":"UPSERT","ResourceRecordSet":{"Name":"app.corecompute-lab.internal","Type":"A","SetIdentifier":"web1","Weight":50,"TTL":10,"ResourceRecords":[{"Value":"$IP1"}]}},
{"Action":"UPSERT","ResourceRecordSet":{"Name":"app.corecompute-lab.internal","Type":"A","SetIdentifier":"web2","Weight":50,"TTL":10,"ResourceRecords":[{"Value":"$IP2"}]}},
{"Action":"UPSERT","ResourceRecordSet":{"Name":"site.corecompute-lab.internal","Type":"A","SetIdentifier":"primary","Failover":"PRIMARY","HealthCheckId":"$HC","TTL":10,"ResourceRecords":[{"Value":"$IP1"}]}},
{"Action":"UPSERT","ResourceRecordSet":{"Name":"site.corecompute-lab.internal","Type":"A","SetIdentifier":"secondary","Failover":"SECONDARY","TTL":10,"ResourceRecords":[{"Value":"$IP2"}]}}]}
EOF
aws route53 change-resource-record-sets --hosted-zone-id $ZONE --change-batch file://rec.json --query "ChangeInfo.Status" --output text
```

### 3. Test from `corecompute-lab-web-1` (EC2 → Connect → Session Manager)
```bash
for i in 1 2 3 4 5 6 7 8; do dig +short app.corecompute-lab.internal; sleep 11; done
dig +short site.corecompute-lab.internal
curl -s http://site.corecompute-lab.internal
```

---

## Lab 3: VPC Peering

```bash
PC=$(aws ec2 create-vpc-peering-connection --vpc-id $VA --peer-vpc-id $VB --tag-specifications "$(T vpc-peering-connection corecompute-lab-peer-a-b)" --query "VpcPeeringConnection.VpcPeeringConnectionId" --output text)
aws ec2 accept-vpc-peering-connection --vpc-peering-connection-id $PC
aws ec2 create-route --route-table-id $RA --destination-cidr-block 10.20.0.0/16 --vpc-peering-connection-id $PC
aws ec2 create-route --route-table-id $RB --destination-cidr-block 10.10.0.0/16 --vpc-peering-connection-id $PC

APPB_IP=$(aws ec2 describe-instances --instance-ids $APPB --query "Reservations[0].Instances[0].PrivateIpAddress" --output text)
echo "On web-1 Session Manager, run: ping -c 3 $APPB_IP"
```

### Prove Route Matters (Delete & Re-add `RB` Route)
```bash
aws ec2 delete-route --route-table-id $RB --destination-cidr-block 10.10.0.0/16
# Ping from web-1 now fails (100% packet loss); then restore:
aws ec2 create-route --route-table-id $RB --destination-cidr-block 10.10.0.0/16 --vpc-peering-connection-id $PC
```

---

## Lab 4: Endpoints Without Internet

### 1. Create Endpoint SG, S3 Gateway Endpoint & 3 SSM Interface Endpoints
```bash
EPSG=$(aws ec2 create-security-group --group-name corecompute-lab-endpoint-sg --description "HTTPS from VPC B" --vpc-id $VB --query GroupId --output text)
aws ec2 authorize-security-group-ingress --group-id $EPSG --ip-permissions "IpProtocol=tcp,FromPort=443,ToPort=443,IpRanges=[{CidrIp=10.20.0.0/16}]"

aws ec2 create-vpc-endpoint --vpc-id $VB --service-name com.amazonaws.us-east-1.s3 --route-table-ids $RB --tag-specifications "$(T vpc-endpoint corecompute-lab-vpce-s3)"
for s in ssm ssmmessages ec2messages; do
  aws ec2 create-vpc-endpoint --vpc-id $VB --vpc-endpoint-type Interface --service-name com.amazonaws.us-east-1.$s --subnet-ids $SB --security-group-ids $EPSG --private-dns-enabled --tag-specifications "$(T vpc-endpoint corecompute-lab-vpce-$s)"
done

aws ec2 describe-vpc-endpoints --filters "Name=tag:Name,Values=corecompute-lab-vpce-*" --query "VpcEndpoints[].[Tags[?Key=='Name']|[0].Value,State]" --output text
aws ec2 reboot-instances --instance-ids $APPB
sleep 90
aws ssm describe-instance-information --query "InstanceInformationList[].[InstanceId,PingStatus]" --output text
```

### 2. Test on `corecompute-lab-app-b` (EC2 → Connect → Session Manager)
```bash
echo "S3:"; aws s3 ls
echo "INTERNET:"; curl -m 5 -s -o /dev/null -w "%{http_code}\n" https://example.com; echo "exit=$?"
```

---

## Lab 5: Reachability Analyzer

```bash
NIP=$(aws ec2 create-network-insights-path --source $W1 --destination $APPB --protocol tcp --destination-port 22 --tag-specifications "$(T network-insights-path corecompute-lab-path-web1-to-appb)" --query "NetworkInsightsPath.NetworkInsightsPathId" --output text)
AN=$(aws ec2 start-network-insights-analysis --network-insights-path-id $NIP --query "NetworkInsightsAnalysis.NetworkInsightsAnalysisId" --output text)
sleep 30
aws ec2 describe-network-insights-analyses --network-insights-analysis-ids $AN --query "NetworkInsightsAnalyses[0].[Status,NetworkPathFound,Explanations[0].ExplanationCode]" --output text

# Fix SG, break route, restore route (3 more analyses)
aws ec2 authorize-security-group-ingress --group-id $SGB --ip-permissions "IpProtocol=tcp,FromPort=22,ToPort=22,IpRanges=[{CidrIp=10.10.0.0/16}]"
AN2=$(aws ec2 start-network-insights-analysis --network-insights-path-id $NIP --query "NetworkInsightsAnalysis.NetworkInsightsAnalysisId" --output text)
aws ec2 delete-route --route-table-id $RA --destination-cidr-block 10.20.0.0/16
AN3=$(aws ec2 start-network-insights-analysis --network-insights-path-id $NIP --query "NetworkInsightsAnalysis.NetworkInsightsAnalysisId" --output text)
aws ec2 create-route --route-table-id $RA --destination-cidr-block 10.20.0.0/16 --vpc-peering-connection-id $PC
AN4=$(aws ec2 start-network-insights-analysis --network-insights-path-id $NIP --query "NetworkInsightsAnalysis.NetworkInsightsAnalysisId" --output text)
sleep 40
for a in $AN2 $AN3 $AN4; do
  aws ec2 describe-network-insights-analyses --network-insights-analysis-ids $a --query "NetworkInsightsAnalyses[0].[NetworkPathFound,Explanations[0].ExplanationCode]" --output text
done
```

---

## Lab 6: Challenges *(Optional)*
- **Challenge A:** Replace peering routes with Transit Gateway `corecompute-lab-tgw` and two VPC attachments, then verify `ping` from `web-1` to `app-b`. Delete attachments and TGW afterwards.
- **Challenge B:** Enable VPC Flow Logs on `corecompute-lab-vpc-b` → CloudWatch log group `/corecompute-lab/flowlogs`, generate failing port 22 traffic, and locate a `REJECT` record for `dstport 22`. Delete flow log and log group afterwards.

---

## Lab 7: Clean Up Everything You Created

```bash
source recover.sh

# 1. Route 53 & Alarm
sed 's/"UPSERT"/"DELETE"/' rec.json > del.json
aws route53 change-resource-record-sets --hosted-zone-id $ZONE --change-batch file://del.json
aws route53 delete-health-check --health-check-id $HC
aws route53 delete-hosted-zone --id $ZONE
aws cloudwatch delete-alarms --alarm-names corecompute-lab-primary-down

# 2. Reachability Analyzer & SG Rule
for a in $(aws ec2 describe-network-insights-analyses --network-insights-path-id $NIP --query "NetworkInsightsAnalyses[].NetworkInsightsAnalysisId" --output text); do
  aws ec2 delete-network-insights-analysis --network-insights-analysis-id $a
done
aws ec2 delete-network-insights-path --network-insights-path-id $NIP
aws ec2 revoke-security-group-ingress --group-id $SGB --ip-permissions "IpProtocol=tcp,FromPort=22,ToPort=22,IpRanges=[{CidrIp=10.10.0.0/16}]"

# 3. VPC Endpoints, Endpoint SG & Peering
aws ec2 delete-vpc-endpoints --vpc-endpoint-ids $(aws ec2 describe-vpc-endpoints --filters "Name=tag:Name,Values=corecompute-lab-vpce-*" --query "VpcEndpoints[].VpcEndpointId" --output text)
sleep 90
aws ec2 delete-security-group --group-id $EPSG
aws ec2 delete-vpc-peering-connection --vpc-peering-connection-id $PC

# 4. EC2s, Network & IAM Role
aws ec2 terminate-instances --instance-ids $W1 $W2 $APPB >/dev/null
aws ec2 wait instance-terminated --instance-ids $W1 $W2 $APPB
aws ec2 detach-internet-gateway --internet-gateway-id $IGW --vpc-id $VA
aws ec2 delete-internet-gateway --internet-gateway-id $IGW
for r in $RA $RB; do aws ec2 delete-route-table --route-table-id $r; done
for s in $SA $SB; do aws ec2 delete-subnet --subnet-id $s; done
for g in $SGA $SGB; do aws ec2 delete-security-group --group-id $g; done
for v in $VA $VB; do aws ec2 delete-vpc --vpc-id $v; done
for p in AmazonSSMManagedInstanceCore AmazonS3ReadOnlyAccess; do
  aws iam detach-role-policy --role-name corecompute-lab-net-ec2-role --policy-arn arn:aws:iam::aws:policy/$p
done
aws iam remove-role-from-instance-profile --instance-profile-name corecompute-lab-net-ec2-role --role-name corecompute-lab-net-ec2-role
aws iam delete-instance-profile --instance-profile-name corecompute-lab-net-ec2-role
aws iam delete-role --role-name corecompute-lab-net-ec2-role

# 5. Verify Nothing Remains (all 4 must print nothing)
aws ec2 describe-vpcs --filters "Name=tag:Name,Values=corecompute-lab-*" --query "Vpcs[].VpcId" --output text
aws ec2 describe-instances --filters "Name=tag:Name,Values=corecompute-lab-*" "Name=instance-state-name,Values=pending,running,stopping,stopped" --query "Reservations[].Instances[].InstanceId" --output text
aws ec2 describe-vpc-endpoints --filters "Name=tag:Name,Values=corecompute-lab-*" --query "VpcEndpoints[?State!='deleted'].VpcEndpointId" --output text
aws route53 list-hosted-zones --query "HostedZones[?contains(Name,'corecompute-lab')].Name" --output text
```
