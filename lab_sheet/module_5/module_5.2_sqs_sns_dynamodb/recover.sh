#!/bin/bash
# Usage: source recover.sh
# Reloads all Module 5.2 AWS resource URLs/ARNs if EC2 Instance Connect disconnects.

export MSYS_NO_PATHCONV=1
export AWS_DEFAULT_REGION=us-east-1

Q=$(aws sqs get-queue-url --queue-name corecompute-lab-orders --query QueueUrl --output text 2>/dev/null)
DLQ=$(aws sqs get-queue-url --queue-name corecompute-lab-orders-dlq --query QueueUrl --output text 2>/dev/null)
[ -n "$DLQ" ] && [ "$DLQ" != "None" ] && DA=$(aws sqs get-queue-attributes --queue-url "$DLQ" --attribute-names QueueArn --query Attributes.QueueArn --output text 2>/dev/null)
F=$(aws sqs get-queue-url --queue-name corecompute-lab-payments.fifo --query QueueUrl --output text 2>/dev/null)

T=$(aws sns list-topics --query "Topics[?ends_with(TopicArn, ':corecompute-lab-order-events')].TopicArn | [0]" --output text 2>/dev/null)
if [ -n "$T" ] && [ "$T" != "None" ]; then
  inventory_SUB=$(aws sns list-subscriptions-by-topic --topic-arn "$T" --query "Subscriptions[?ends_with(Endpoint, ':corecompute-lab-inventory-queue')].SubscriptionArn | [0]" --output text 2>/dev/null)
  analytics_SUB=$(aws sns list-subscriptions-by-topic --topic-arn "$T" --query "Subscriptions[?ends_with(Endpoint, ':corecompute-lab-analytics-queue')].SubscriptionArn | [0]" --output text 2>/dev/null)
fi

echo "Recovered Module 5.2 variables:"
echo "  Q=$Q"
echo "  DLQ=$DLQ"
echo "  F=$F"
echo "  T=$T"
echo "  analytics_SUB=$analytics_SUB"
