#!/usr/bin/env bash
#
# AWS Distributed Load Testing with ECS Fargate
#
# Prerequisites:
#   - AWS CLI configured with appropriate credentials
#   - Docker installed (for building/pushing images)
#   - An ECR repository (created by this script if needed)
#
# Usage:
#   ./scripts/aws-distributed-load.sh setup          # One-time setup (ECR repo, ECS cluster)
#   ./scripts/aws-distributed-load.sh build           # Build & push Docker image to ECR
#   ./scripts/aws-distributed-load.sh run [workers]   # Run distributed load test with N workers
#   ./scripts/aws-distributed-load.sh status          # Check status of running tasks
#   ./scripts/aws-distributed-load.sh stop            # Stop all running tasks
#   ./scripts/aws-distributed-load.sh teardown        # Remove all AWS resources
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
cd "$PROJECT_DIR"

# Configuration - modify these as needed
AWS_REGION="${AWS_REGION:-us-east-1}"
CLUSTER_NAME="${CLUSTER_NAME:-gatling-load-test}"
ECR_REPO_NAME="${ECR_REPO_NAME:-gatling-zuper-loadtest}"
TASK_FAMILY="${TASK_FAMILY:-gatling-loadtest}"
TASK_CPU="${TASK_CPU:-1024}"          # 1 vCPU
TASK_MEMORY="${TASK_MEMORY:-2048}"    # 2 GB
WORKERS="${2:-4}"

# Default load test parameters
SIMULATION="${SIMULATION:-example.DispatchBoardConstantLoadSimulation}"
VU="${VU:-50}"
CONSTANT_USERS="${CONSTANT_USERS:-25}"
DURATION_SEC="${DURATION_SEC:-180}"
SPIKE_USERS="${SPIKE_USERS:-100}"
MAX_RT="${MAX_RT:-5000}"
SUCCESS_PCT="${SUCCESS_PCT:-90.0}"

get_account_id() {
  aws sts get-caller-identity --query Account --output text
}

get_ecr_uri() {
  local account_id
  account_id=$(get_account_id)
  echo "${account_id}.dkr.ecr.${AWS_REGION}.amazonaws.com/${ECR_REPO_NAME}"
}

setup() {
  echo "=== Setting up AWS infrastructure ==="

  # Create ECR repository
  echo "Creating ECR repository..."
  aws ecr create-repository \
    --repository-name "$ECR_REPO_NAME" \
    --region "$AWS_REGION" \
    --image-scanning-configuration scanOnPush=true \
    2>/dev/null || echo "ECR repository already exists"

  # Create ECS cluster
  echo "Creating ECS cluster..."
  aws ecs create-cluster \
    --cluster-name "$CLUSTER_NAME" \
    --region "$AWS_REGION" \
    --capacity-providers FARGATE \
    --default-capacity-provider-strategy capacityProvider=FARGATE,weight=1 \
    2>/dev/null || echo "ECS cluster already exists"

  # Create CloudWatch log group
  echo "Creating CloudWatch log group..."
  aws logs create-log-group \
    --log-group-name "/ecs/${TASK_FAMILY}" \
    --region "$AWS_REGION" \
    2>/dev/null || echo "Log group already exists"

  # Create IAM execution role if it doesn't exist
  echo "Checking IAM execution role..."
  aws iam get-role --role-name ecsTaskExecutionRole 2>/dev/null || {
    echo "Creating ecsTaskExecutionRole..."
    aws iam create-role \
      --role-name ecsTaskExecutionRole \
      --assume-role-policy-document '{
        "Version": "2012-10-17",
        "Statement": [{
          "Effect": "Allow",
          "Principal": {"Service": "ecs-tasks.amazonaws.com"},
          "Action": "sts:AssumeRole"
        }]
      }'
    aws iam attach-role-policy \
      --role-name ecsTaskExecutionRole \
      --policy-arn arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy
  }

  echo ""
  echo "Setup complete! Next: ./scripts/aws-distributed-load.sh build"
}

build_and_push() {
  echo "=== Building and pushing Docker image ==="

  local ecr_uri
  ecr_uri=$(get_ecr_uri)

  # Login to ECR
  echo "Logging into ECR..."
  aws ecr get-login-password --region "$AWS_REGION" | \
    docker login --username AWS --password-stdin "${ecr_uri%%/*}"

  # Build Docker image
  echo "Building Docker image..."
  docker build -t "$ECR_REPO_NAME" .

  # Tag and push
  echo "Pushing to ECR..."
  docker tag "${ECR_REPO_NAME}:latest" "${ecr_uri}:latest"
  docker push "${ecr_uri}:latest"

  echo ""
  echo "Image pushed: ${ecr_uri}:latest"
  echo "Next: ./scripts/aws-distributed-load.sh run [number-of-workers]"
}

register_task_definition() {
  local ecr_uri
  ecr_uri=$(get_ecr_uri)
  local account_id
  account_id=$(get_account_id)

  echo "Registering task definition..."
  aws ecs register-task-definition \
    --family "$TASK_FAMILY" \
    --region "$AWS_REGION" \
    --network-mode awsvpc \
    --requires-compatibilities FARGATE \
    --cpu "$TASK_CPU" \
    --memory "$TASK_MEMORY" \
    --execution-role-arn "arn:aws:iam::${account_id}:role/ecsTaskExecutionRole" \
    --container-definitions "[{
      \"name\": \"gatling\",
      \"image\": \"${ecr_uri}:latest\",
      \"essential\": true,
      \"environment\": [
        {\"name\": \"SIMULATION\", \"value\": \"${SIMULATION}\"},
        {\"name\": \"VU\", \"value\": \"${VU}\"},
        {\"name\": \"CONSTANT_USERS\", \"value\": \"${CONSTANT_USERS}\"},
        {\"name\": \"DURATION_SEC\", \"value\": \"${DURATION_SEC}\"},
        {\"name\": \"SPIKE_USERS\", \"value\": \"${SPIKE_USERS}\"},
        {\"name\": \"MAX_RT\", \"value\": \"${MAX_RT}\"},
        {\"name\": \"SUCCESS_PCT\", \"value\": \"${SUCCESS_PCT}\"}
      ],
      \"logConfiguration\": {
        \"logDriver\": \"awslogs\",
        \"options\": {
          \"awslogs-group\": \"/ecs/${TASK_FAMILY}\",
          \"awslogs-region\": \"${AWS_REGION}\",
          \"awslogs-stream-prefix\": \"gatling\"
        }
      }
    }]" > /dev/null

  echo "Task definition registered."
}

get_default_vpc_and_subnet() {
  # Get default VPC
  VPC_ID=$(aws ec2 describe-vpcs \
    --filters "Name=isDefault,Values=true" \
    --query "Vpcs[0].VpcId" --output text \
    --region "$AWS_REGION")

  # Get first subnet in the VPC
  SUBNET_ID=$(aws ec2 describe-subnets \
    --filters "Name=vpc-id,Values=${VPC_ID}" \
    --query "Subnets[0].SubnetId" --output text \
    --region "$AWS_REGION")

  # Get or create security group allowing outbound
  SG_ID=$(aws ec2 describe-security-groups \
    --filters "Name=group-name,Values=gatling-loadtest-sg" "Name=vpc-id,Values=${VPC_ID}" \
    --query "SecurityGroups[0].GroupId" --output text \
    --region "$AWS_REGION" 2>/dev/null || echo "None")

  if [[ "$SG_ID" == "None" ]]; then
    SG_ID=$(aws ec2 create-security-group \
      --group-name gatling-loadtest-sg \
      --description "Security group for Gatling load test" \
      --vpc-id "$VPC_ID" \
      --query "GroupId" --output text \
      --region "$AWS_REGION")
    echo "Created security group: $SG_ID"
  fi
}

run_distributed() {
  local num_workers="${1:-$WORKERS}"

  echo "=== Running Distributed Load Test ==="
  echo "Workers: $num_workers"
  echo "Simulation: $SIMULATION"
  echo "Each worker: $CONSTANT_USERS users/sec for ${DURATION_SEC}s"
  echo "Total load: $((CONSTANT_USERS * num_workers)) users/sec"
  echo ""

  register_task_definition
  get_default_vpc_and_subnet

  echo "Launching $num_workers Fargate tasks..."
  for i in $(seq 1 "$num_workers"); do
    echo "  Starting worker $i..."
    aws ecs run-task \
      --cluster "$CLUSTER_NAME" \
      --task-definition "$TASK_FAMILY" \
      --launch-type FARGATE \
      --count 1 \
      --network-configuration "awsvpcConfiguration={subnets=[${SUBNET_ID}],securityGroups=[${SG_ID}],assignPublicIp=ENABLED}" \
      --region "$AWS_REGION" \
      --query "tasks[0].taskArn" --output text
  done

  echo ""
  echo "All workers launched!"
  echo "Monitor with: ./scripts/aws-distributed-load.sh status"
  echo "View logs:    aws logs tail /ecs/${TASK_FAMILY} --follow --region ${AWS_REGION}"
  echo "Stop all:     ./scripts/aws-distributed-load.sh stop"
}

check_status() {
  echo "=== Load Test Status ==="
  echo ""

  local tasks
  tasks=$(aws ecs list-tasks \
    --cluster "$CLUSTER_NAME" \
    --region "$AWS_REGION" \
    --query "taskArns" --output text)

  if [[ -z "$tasks" || "$tasks" == "None" ]]; then
    echo "No running tasks found."
    return
  fi

  aws ecs describe-tasks \
    --cluster "$CLUSTER_NAME" \
    --tasks $tasks \
    --region "$AWS_REGION" \
    --query "tasks[].{TaskArn:taskArn,Status:lastStatus,CPU:cpu,Memory:memory,StartedAt:startedAt,StoppedAt:stoppedAt}" \
    --output table
}

stop_all() {
  echo "=== Stopping All Load Test Tasks ==="

  local tasks
  tasks=$(aws ecs list-tasks \
    --cluster "$CLUSTER_NAME" \
    --region "$AWS_REGION" \
    --query "taskArns[]" --output text)

  if [[ -z "$tasks" || "$tasks" == "None" ]]; then
    echo "No running tasks to stop."
    return
  fi

  for task_arn in $tasks; do
    echo "Stopping: $task_arn"
    aws ecs stop-task \
      --cluster "$CLUSTER_NAME" \
      --task "$task_arn" \
      --reason "Manual stop from load test controller" \
      --region "$AWS_REGION" > /dev/null
  done

  echo "All tasks stopped."
}

teardown() {
  echo "=== Tearing Down AWS Resources ==="
  read -rp "Are you sure you want to delete all load test resources? (yes/no): " confirm
  if [[ "$confirm" != "yes" ]]; then
    echo "Aborted."
    exit 0
  fi

  echo "Stopping any running tasks..."
  stop_all 2>/dev/null || true

  echo "Deleting ECS cluster..."
  aws ecs delete-cluster --cluster "$CLUSTER_NAME" --region "$AWS_REGION" 2>/dev/null || true

  echo "Deleting ECR repository..."
  aws ecr delete-repository --repository-name "$ECR_REPO_NAME" --region "$AWS_REGION" --force 2>/dev/null || true

  echo "Deleting CloudWatch log group..."
  aws logs delete-log-group --log-group-name "/ecs/${TASK_FAMILY}" --region "$AWS_REGION" 2>/dev/null || true

  echo "Deleting security group..."
  get_default_vpc_and_subnet 2>/dev/null || true
  aws ec2 delete-security-group --group-id "$SG_ID" --region "$AWS_REGION" 2>/dev/null || true

  echo "Teardown complete."
}

# Main command router
case "${1:-help}" in
  setup)
    setup
    ;;
  build)
    build_and_push
    ;;
  run)
    run_distributed "${2:-$WORKERS}"
    ;;
  status)
    check_status
    ;;
  stop)
    stop_all
    ;;
  teardown)
    teardown
    ;;
  help|*)
    echo "AWS Distributed Load Testing"
    echo ""
    echo "Usage: $0 <command> [options]"
    echo ""
    echo "Commands:"
    echo "  setup              Create AWS resources (ECR, ECS, IAM)"
    echo "  build              Build Docker image and push to ECR"
    echo "  run [workers]      Run N Fargate workers (default: $WORKERS)"
    echo "  status             Check status of running tasks"
    echo "  stop               Stop all running tasks"
    echo "  teardown           Delete all AWS resources"
    echo ""
    echo "Environment variables:"
    echo "  AWS_REGION=$AWS_REGION"
    echo "  SIMULATION=$SIMULATION"
    echo "  CONSTANT_USERS=$CONSTANT_USERS"
    echo "  DURATION_SEC=$DURATION_SEC"
    echo "  WORKERS=$WORKERS"
    echo ""
    echo "Examples:"
    echo "  # Run 4 workers, each generating 25 users/sec (total: 100 users/sec)"
    echo "  CONSTANT_USERS=25 ./scripts/aws-distributed-load.sh run 4"
    echo ""
    echo "  # Run spike test with 8 workers"
    echo "  SIMULATION=example.DispatchBoardSpikeSimulation SPIKE_USERS=50 ./scripts/aws-distributed-load.sh run 8"
    ;;
esac
