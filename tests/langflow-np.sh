#!/usr/bin/env bash

# Langflow Production Network Policy Test Script

set -o pipefail

# Output formatting
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Function to handle errors but continue execution
handle_error() {
  local exit_code=$1
  local line_number=$2
  echo -e "${YELLOW}Warning: Error on line $line_number: Command exited with status $exit_code${NC}"
  echo "Continuing script execution..."
}
trap 'handle_error $? $LINENO' ERR

# Function to display script usage
show_usage() {
  echo "Usage: $0 [OPTIONS]"
  echo "Langflow Production Network Policy Testing Script"
  echo
  echo "Options:"
  echo "  -n, --namespace NS    Namespace to use (default: kubert-langflow)"
  echo "  -d, --diagnostic      Run in diagnostic mode (more verbose output)"
  echo "  -h, --help            Show this help message"
  echo
  echo "Examples:"
  echo "  $0                    Test policies in kubert-langflow namespace"
  echo "  $0 -n custom-ns       Test policies in custom-ns namespace"
}

# Parse command line arguments
NAMESPACE="kubert-langflow"
DIAGNOSTIC=false

while [[ $# -gt 0 ]]; do
  case $1 in
    -n|--namespace)
      NAMESPACE="$2"
      shift 2
      ;;
    -d|--diagnostic)
      DIAGNOSTIC=true
      shift
      ;;
    -h|--help)
      show_usage
      exit 0
      ;;
    *)
      echo "Unknown option: $1"
      show_usage
      exit 1
      ;;
  esac
done

# Function to get the main application container name in a pod
get_app_container() {
  local pod_name=$1
  local namespace=$2
  
  # Get all containers in the pod
  local containers
  containers=$(kubectl get pod "$pod_name" -n "$namespace" -o jsonpath='{.spec.containers[*].name}')
  
  # Identify the application container (skip common sidecars)
  for container in $containers; do
    if [[ "$container" != "istio-proxy" && "$container" != "envoy" && "$container" != "linkerd-proxy" && "$container" != "consul-connect" ]]; then
      echo "$container"
      return 0
    fi
  done
  
  # Fallback: return the first container
  echo "$containers" | awk '{print $1}'
}

# Function to install curl in a pod if it's not already installed
install_curl_if_needed() {
  local pod_name=$1
  local namespace=$2
  local container_name=$3
  
  if [ -z "$container_name" ]; then
    container_name=$(get_app_container "$pod_name" "$namespace")
  fi
  
  echo "Using container: $container_name in pod $pod_name"
  
  if ! kubectl exec -n "$namespace" "$pod_name" -c "$container_name" -- which curl &>/dev/null; then
    echo -e "${BLUE}Installing curl in pod $pod_name (container: $container_name)...${NC}"
    if kubectl exec -n "$namespace" "$pod_name" -c "$container_name" -- which apt-get &>/dev/null; then
      kubectl exec -n "$namespace" "$pod_name" -c "$container_name" -- apt-get update -qq > /dev/null 2>&1 || true
      kubectl exec -n "$namespace" "$pod_name" -c "$container_name" -- apt-get install -y curl -qq > /dev/null 2>&1 || true
    elif kubectl exec -n "$namespace" "$pod_name" -c "$container_name" -- which apk &>/dev/null; then
      kubectl exec -n "$namespace" "$pod_name" -c "$container_name" -- apk add --no-cache curl > /dev/null 2>&1 || true
    elif kubectl exec -n "$namespace" "$pod_name" -c "$container_name" -- which yum &>/dev/null; then
      kubectl exec -n "$namespace" "$pod_name" -c "$container_name" -- yum install -y curl > /dev/null 2>&1 || true
    elif kubectl exec -n "$namespace" "$pod_name" -c "$container_name" -- which microdnf &>/dev/null; then
      kubectl exec -n "$namespace" "$pod_name" -c "$container_name" -- microdnf install -y curl > /dev/null 2>&1 || true
    fi
    echo -e "${GREEN}Curl installation attempted in pod $pod_name (container: $container_name)${NC}"
  fi
}

# Function to test HTTP connectivity and report results clearly
test_connectivity() {
  local namespace=$1
  local from_pod=$2
  local to_ip=$3
  local to_port=$4
  local to_name=$5
  local expected=$6
  local container_name=$7
  
  if [ -z "$container_name" ]; then
    container_name=$(get_app_container "$from_pod" "$namespace")
  fi
  
  echo -n "Testing $from_pod (container: $container_name) → $to_name ($to_ip:$to_port): "
  
  local max_retries=3
  local retry=0
  local result=1
  local output=""
  
  while [ $retry -lt $max_retries ] && [ $result -ne 0 ]; do
    if $DIAGNOSTIC; then
      echo -e "\n${BLUE}Debug: Running curl from pod $from_pod container $container_name to http://$to_ip:$to_port${NC}"
    fi
    output=$(kubectl exec -n "$namespace" "$from_pod" -c "$container_name" -- curl -s --connect-timeout 3 "http://$to_ip:$to_port" 2>&1) || true
    result=$?
    
    if $DIAGNOSTIC && [ $result -ne 0 ]; then
      echo -e "${BLUE}Debug: Command failed with exit code $result. Output: $output${NC}"
    fi
    
    if [ $result -ne 0 ] && [ "$expected" == "success" ]; then
      (( retry++ ))
      if [ $retry -lt $max_retries ]; then
        echo -n "retrying... "
        sleep 2
      fi
    else
      break
    fi
  done
  
  if [[ "$expected" == "success" && $result -eq 0 ]]; then
    echo -e "${GREEN}SUCCESS${NC}"
  elif [[ "$expected" == "fail" && $result -ne 0 ]]; then
    echo -e "${GREEN}BLOCKED (as expected)${NC}"
  else
    if [[ "$expected" == "success" ]]; then
      echo -e "${RED}FAILED (should be allowed)${NC}"
      echo "  Exit code: $result"
      echo "  Output: $output"
    else
      echo -e "${RED}FAILED (should be blocked)${NC}"
      echo "  Exit code: $result"
    fi
  fi
}

# Function to test TCP connectivity (e.g. for PostgreSQL)
test_tcp_connectivity() {
  local namespace=$1
  local from_pod=$2
  local to_ip=$3
  local to_port=$4
  local to_name=$5
  local expected=$6
  local container_name=$7

  if [ -z "$container_name" ]; then
    container_name=$(get_app_container "$from_pod" "$namespace")
  fi

  echo -n "Testing TCP $from_pod (container: $container_name) → $to_name ($to_ip:$to_port): "

  # Use bash's /dev/tcp for a lightweight connectivity test
  output=$(kubectl exec -n "$namespace" "$from_pod" -c "$container_name" -- bash -c "echo > /dev/tcp/$to_ip/$to_port" 2>&1)
  result=$?

  if [[ "$expected" == "success" && $result -eq 0 ]]; then
    echo -e "${GREEN}SUCCESS${NC}"
  elif [[ "$expected" == "fail" && $result -ne 0 ]]; then
    echo -e "${GREEN}BLOCKED (as expected)${NC}"
  else
    if [[ "$expected" == "success" ]]; then
      echo -e "${RED}FAILED (should be allowed)${NC}"
      echo "  Exit code: $result"
      echo "  Output: $output"
    else
      echo -e "${RED}FAILED (should be blocked)${NC}"
      echo "  Exit code: $result"
    fi
  fi
}
# Main execution logic
echo -e "${BLUE}=== Testing Langflow Deployment in Namespace: $NAMESPACE ===${NC}"

# Verify the namespace exists
if ! kubectl get namespace "$NAMESPACE" &>/dev/null; then
  echo -e "${RED}Error: Namespace $NAMESPACE does not exist!${NC}"
  exit 1
fi

echo -e "${BLUE}=== Identifying Langflow Components ===${NC}"
# Determine Frontend deployment (try common labels)
if kubectl get deployment -n "$NAMESPACE" -l 'app.kubernetes.io/component=frontend' &>/dev/null; then
  FRONTEND_LABEL='app.kubernetes.io/component=frontend'
  echo "Frontend found with label: $FRONTEND_LABEL"
elif kubectl get deployment -n "$NAMESPACE" -l 'app=langflow-ide-frontend' &>/dev/null; then
  FRONTEND_LABEL='app=langflow-ide-frontend'
  echo "Frontend found with label: $FRONTEND_LABEL"
else
  echo -e "${YELLOW}Warning: Langflow frontend deployment not found with common labels${NC}"
  echo "Please provide the correct label: "
  read -r FRONTEND_LABEL
fi

# Determine Backend statefulset
if kubectl get statefulset -n "$NAMESPACE" -l 'app.kubernetes.io/component=backend' &>/dev/null; then
  BACKEND_LABEL='app.kubernetes.io/component=backend'
  echo "Backend found with label: $BACKEND_LABEL"
elif kubectl get statefulset -n "$NAMESPACE" -l 'app=langflow-ide-backend' &>/dev/null; then
  BACKEND_LABEL='app=langflow-ide-backend'
  echo "Backend found with label: $BACKEND_LABEL"
else
  echo -e "${YELLOW}Warning: Langflow backend statefulset not found with common labels${NC}"
  echo "Please provide the correct label: "
  read -r BACKEND_LABEL
fi

# Determine Database statefulset
if kubectl get statefulset -n "$NAMESPACE" -l 'app.kubernetes.io/instance=postgresql-langflow' &>/dev/null; then
  DB_LABEL='app.kubernetes.io/instance=postgresql-langflow'
  echo "Database found with label: $DB_LABEL"
elif kubectl get statefulset -n "$NAMESPACE" -l 'app=postgresql-langflow' &>/dev/null; then
  DB_LABEL='app=postgresql-langflow'
  echo "Database found with label: $DB_LABEL"
else
  echo -e "${YELLOW}Warning: PostgreSQL statefulset not found with common labels${NC}"
  echo "Please provide the correct label: "
  read -r DB_LABEL
fi

# Get pod names for each component
FRONTEND_POD=$(kubectl get pods -n "$NAMESPACE" -l "$FRONTEND_LABEL" -o name | head -n 1 | sed 's/pod\///')
BACKEND_POD=$(kubectl get pods -n "$NAMESPACE" -l "$BACKEND_LABEL" -o name | head -n 1 | sed 's/pod\///')
DB_POD=$(kubectl get pods -n "$NAMESPACE" -l "$DB_LABEL" -o name | head -n 1 | sed 's/pod\///')

echo "Frontend Pod: $FRONTEND_POD"
echo "Backend Pod: $BACKEND_POD"
echo "Database Pod: $DB_POD"

# Identify container names
FRONTEND_CONTAINER=$(get_app_container "$FRONTEND_POD" "$NAMESPACE")
BACKEND_CONTAINER=$(get_app_container "$BACKEND_POD" "$NAMESPACE")
DB_CONTAINER=$(get_app_container "$DB_POD" "$NAMESPACE")

echo "Frontend Container: $FRONTEND_CONTAINER"
echo "Backend Container: $BACKEND_CONTAINER"
echo "Database Container: $DB_CONTAINER"

# Get pod IPs for connectivity tests
FRONTEND_IP=$(kubectl get pod "$FRONTEND_POD" -n "$NAMESPACE" -o jsonpath='{.status.podIP}')
BACKEND_IP=$(kubectl get pod "$BACKEND_POD" -n "$NAMESPACE" -o jsonpath='{.status.podIP}')
DB_IP=$(kubectl get pod "$DB_POD" -n "$NAMESPACE" -o jsonpath='{.status.podIP}')

echo "Frontend IP: $FRONTEND_IP"
echo "Backend IP: $BACKEND_IP"
echo "Database IP: $DB_IP"

##############################
# Pre-Policy Connectivity Tests
##############################
echo -e "\n${BLUE}=== Pre-Policy Connectivity Tests ===${NC}"

# Ensure curl is installed where needed
# install_curl_if_needed "$FRONTEND_POD" "$NAMESPACE" "$FRONTEND_CONTAINER"
# install_curl_if_needed "$BACKEND_POD" "$NAMESPACE" "$BACKEND_CONTAINER"

# Test 1: Frontend → Backend (HTTP, should succeed)
echo -e "\n${BLUE}Test 1: Frontend to Backend (HTTP)${NC}"
test_connectivity "$NAMESPACE" "$FRONTEND_POD" "$BACKEND_IP" "80" "Backend" "success" "$FRONTEND_CONTAINER"

# Test 2: Frontend → Database (HTTP, baseline expected to succeed if no policy is applied)
echo -e "\n${BLUE}Test 2: Frontend to Database (HTTP)${NC}"
test_connectivity "$NAMESPACE" "$FRONTEND_POD" "$DB_IP" "80" "Database" "success" "$FRONTEND_CONTAINER"

# Test 3: Backend → Database (TCP on port 5432, should succeed)

echo -e "\n${BLUE}Test 3: Backend to Database (TCP)${NC}"
test_tcp_connectivity "$NAMESPACE" "$BACKEND_POD" "$DB_IP" "5432" "Database" "success" "$BACKEND_CONTAINER"

echo -e "\n${YELLOW}Pre-policy connectivity tests complete.${NC}"

# ##############################
# # Post-Policy Connectivity Tests
# ##############################
# echo -e "\n${BLUE}=== Post-Policy Connectivity Tests ===${NC}"

# # In a typical helm deployment, the applied policies might:
# # - Allow traffic from Frontend to Backend.
# # - Block direct Frontend to Database access.
# # - Allow Backend to Database connectivity.
# #
# # Adjust the expected outcomes below as appropriate for your helm chart configuration.

# # Test 1: Frontend → Backend (HTTP, should succeed)
# echo -e "\n${BLUE}Test 1: Frontend to Backend (HTTP)${NC}"
# test_connectivity "$NAMESPACE" "$FRONTEND_POD" "$BACKEND_IP" "80" "Backend" "success" "$FRONTEND_CONTAINER"

# # Test 2: Frontend → Database (HTTP, expected to be blocked by helm network policies)
# echo -e "\n${BLUE}Test 2: Frontend to Database (HTTP)${NC}"
# test_connectivity "$NAMESPACE" "$FRONTEND_POD" "$DB_IP" "80" "Database" "fail" "$FRONTEND_CONTAINER"

# # Test 3: Backend → Database (TCP on port 5432, should succeed)
# echo -e "\n${BLUE}Test 3: Backend to Database (TCP)${NC}"
# test_tcp_connectivity "$NAMESPACE" "$BACKEND_POD" "$DB_IP" "5432" "Database" "success" "$BACKEND_CONTAINER"

# echo -e "\n${GREEN}Production Network Policy Testing Complete!${NC}"