#!/usr/bin/env bash

#===============================================================================
# Kubernetes Network Policy Test Script
#===============================================================================
# Author:      Patryk Golabek
# Description: Creates a test environment with Nginx pods to validate Kubernetes
#              Network Policies. The script demonstrates:
#              - Basic connectivity testing
#              - Default deny policies
#              - Single-service policies
#              - Multi-tier application policies
#              - Label-specific policies
#              - Egress policies
#
# Usage:       ./network-policy-test.sh
#
# Requirements:
#   - kubectl with access to a Kubernetes cluster
#   - Network policy support enabled in the cluster
#   - Permission to create namespaces and pods
#
# Environment: 
#   - Tested on Kubernetes v1.24+
#   - Works with Calico, Cilium, and other CNI plugins that support NetworkPolicy
#===============================================================================

set -o pipefail

# Output formatting
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m' # No Color

# Script configuration
NAMESPACE="np-test"
SLEEP_AFTER_POLICY=10  # Time to wait after applying policies (seconds)
POD_TIMEOUT=60         # Time to wait for pods to be ready (seconds)

echo -e "${CYAN}${BOLD}Kubernetes Network Policy Test Script${NC}"
echo -e "${CYAN}Testing environment setup, validation and cleanup${NC}"
echo

# Function to handle errors but continue execution
handle_error() {
  local exit_code=$1
  local line_number=$2
  echo -e "${YELLOW}Warning: Error on line $line_number: Command exited with status $exit_code${NC}"
  echo "Continuing script execution..."
}

# Instead of using set -e which exits on any error, we'll track errors manually
trap 'handle_error $? $LINENO' ERR

# Function to check if kubectl is available
check_kubectl() {
  if ! command -v kubectl &> /dev/null; then
    echo -e "${RED}Error: kubectl command not found.${NC}"
    echo "Please install kubectl and configure access to a Kubernetes cluster."
    exit 1
  fi
  
  # Check if we can access the Kubernetes API
  if ! kubectl get namespaces &> /dev/null; then
    echo -e "${RED}Error: Unable to access the Kubernetes API.${NC}"
    echo "Please check your Kubernetes configuration and permissions."
    exit 1
  fi
}

# Function to check if network policy is supported
check_network_policy_support() {
  echo "Checking for Kubernetes NetworkPolicy support..."
  
  # First approach: Look for networkpolicies with networking.k8s.io/v1
  if kubectl api-resources | grep -E "networkpolicies.*networking.k8s.io/v1" &>/dev/null; then
    echo -e "${GREEN}✓ Standard Kubernetes NetworkPolicy support detected${NC}"
    return 0
  fi
  
  # Second approach: Look for any networkpolicies
  if kubectl api-resources | grep -i networkpolicies &>/dev/null; then
    echo -e "${GREEN}✓ NetworkPolicy support detected (possibly via CRD)${NC}"
    return 0
  fi
  
  # If we get here, no network policy support was found
  echo -e "${RED}Error: NetworkPolicies don't appear to be supported by your cluster.${NC}"
  echo "Please ensure your CNI plugin supports Network Policies."
  exit 1
}

# Function to check if namespace exists and delete it if it does
cleanup_namespace() {
  if kubectl get namespace $NAMESPACE &>/dev/null; then
    echo -e "${BLUE}=== Cleaning up existing $NAMESPACE namespace ===${NC}"
    kubectl delete namespace $NAMESPACE
    
    # Wait for namespace to be fully deleted
    while kubectl get namespace $NAMESPACE &>/dev/null; do
      echo "Waiting for namespace deletion to complete..."
      sleep 2
    done
    echo -e "${GREEN}Previous namespace deleted successfully.${NC}"
  fi
}

# Function to install curl in a pod if it's not already installed
install_curl_if_needed() {
  local pod_name=$1
  local namespace=$2
  local container_name=$3

  local container_flag=""
  if [ -n "$container_name" ]; then
    container_flag="-c $container_name"
  fi
  
  # Check if curl is already installed
  if ! kubectl exec -n $namespace $pod_name $container_flag -- which curl &>/dev/null; then
    echo -e "${BLUE}Installing curl in $pod_name${container_name:+ in $container_name} ...${NC}"
    kubectl exec -n $namespace $pod_name $container_flag -- apt-get update -qq > /dev/null || true
    kubectl exec -n $namespace $pod_name $container_flag -- apt-get install -y curl -qq > /dev/null || true
    echo -e "${GREEN}Curl installed in $pod_name${container_name:+ in $container_name}${NC}"
  fi
}

# Function to test connectivity and report results clearly
test_connectivity() {
  local namespace=$1
  local from_pod=$2
  local to_ip=$3
  local to_port=$4
  local to_name=$5
  local expected=$6
  local container_name=$7
  
  local container_flag=""
  if [ -n "$container_name" ]; then
    container_flag="-c $container_name"
  fi
  
  echo -n "Testing $from_pod${container_name:+ ($container_name)} → $to_name ($to_ip:$to_port): "
  
  local max_retries=3
  local retry=0
  local result=1
  local output=""
  
  while [ $retry -lt $max_retries ] && [ $result -ne 0 ]; do
    output=$(kubectl exec -n $namespace $from_pod $container_flag -- curl -s --connect-timeout 3 "http://$to_ip:$to_port" 2>&1)
    result=$?
    
    if [ $result -ne 0 ] && [ $expected == "success" ]; then
      # If we expected success but got failure, retry
      (( retry++ ))
      if [ $retry -lt $max_retries ]; then
        echo -n "retrying... "
        sleep 2
      fi
    else
      # If we got the expected result or expected failure, no need to retry
      break
    fi
  done
  
  if [[ $expected == "success" && $result -eq 0 ]]; then
    echo -e "${GREEN}SUCCESS${NC}"
    return 0
  elif [[ $expected == "fail" && $result -ne 0 ]]; then
    echo -e "${GREEN}BLOCKED (as expected)${NC}"
    return 0
  else
    if [[ $expected == "success" ]]; then
      echo -e "${RED}FAILED (should be allowed)${NC}"
      echo "  Exit code: $result"
    else
      echo -e "${RED}FAILED (should be blocked)${NC}"
      echo "  Exit code: $result"
    fi
    return 0
  fi
}

# Function to apply a policy and wait for it to take effect
apply_policy() {
  local policy_yaml="$1"
  local policy_name="$2"
  
  echo -e "${BLUE}Applying policy: $policy_name${NC}"
  echo "$policy_yaml" | kubectl apply -f - || {
    echo -e "${YELLOW}Warning: Failed to apply policy $policy_name${NC}"
    return 0
  }
  echo "Waiting for policy to take effect..."
  sleep $SLEEP_AFTER_POLICY
}

# Main execution starts here
# Perform pre-flight checks
check_kubectl
check_network_policy_support

# Clean up any existing test environment
cleanup_namespace

# Create a clean test environment
echo -e "${BLUE}=== Creating Test Environment ===${NC}"
kubectl create namespace $NAMESPACE
kubectl label namespace $NAMESPACE purpose=testing

echo -e "${BLUE}=== Creating Test Pods ===${NC}"
# Create frontend pod
kubectl run frontend --namespace $NAMESPACE --labels="app=frontend,tier=web" --image=nginx

# Create backend pod
kubectl run backend --namespace $NAMESPACE --labels="app=backend,tier=api" --image=nginx

# Create database pod
kubectl run database --namespace $NAMESPACE --labels="app=database,tier=data" --image=nginx

# Create test client pod with networking tools
kubectl run test-client --namespace $NAMESPACE --labels="app=test" --image=nicolaka/netshoot -- sleep infinity

echo -e "${BLUE}=== Waiting for Pods to Start ===${NC}"
echo "Waiting for frontend pod..."
kubectl wait --for=condition=Ready pod/frontend -n $NAMESPACE --timeout="${POD_TIMEOUT}s"
echo "Waiting for backend pod..."
kubectl wait --for=condition=Ready pod/backend -n $NAMESPACE --timeout="${POD_TIMEOUT}s"
echo "Waiting for database pod..."
kubectl wait --for=condition=Ready pod/database -n $NAMESPACE --timeout="${POD_TIMEOUT}s"
echo "Waiting for test-client pod..."
kubectl wait --for=condition=Ready pod/test-client -n $NAMESPACE --timeout="${POD_TIMEOUT}s"

# Get the pod IPs to use in our tests
FRONTEND_IP=$(kubectl get pod frontend -n $NAMESPACE -o jsonpath='{.status.podIP}')
BACKEND_IP=$(kubectl get pod backend -n $NAMESPACE -o jsonpath='{.status.podIP}')
DATABASE_IP=$(kubectl get pod database -n $NAMESPACE -o jsonpath='{.status.podIP}')

echo "Frontend IP: $FRONTEND_IP"
echo "Backend IP: $BACKEND_IP"
echo "Database IP: $DATABASE_IP"

# Test 1: Baseline Connectivity (No Policies)
echo
echo -e "${BLUE}=== TEST 1: Baseline Connectivity (No Policies) ===${NC}"
echo "All traffic should be allowed by default"

test_connectivity "$NAMESPACE"  "test-client" "$FRONTEND_IP" "80" "frontend" "success"
test_connectivity "$NAMESPACE"  "test-client" "$BACKEND_IP" "80" "backend" "success"
test_connectivity "$NAMESPACE"  "test-client" "$DATABASE_IP" "80" "database" "success"

# Test 2: Default Deny Policy
echo
echo -e "${BLUE}=== TEST 2: Default Deny Policy ===${NC}"
echo "Creating policy to deny all traffic"

apply_policy "$(cat <<EOF
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: default-deny-all
  namespace: $NAMESPACE
spec:
  podSelector: {}
  policyTypes:
  - Ingress
  ingress: []
EOF
)" "default-deny-all"

test_connectivity "$NAMESPACE"  "test-client" "$FRONTEND_IP" "80" "frontend" "fail"
test_connectivity "$NAMESPACE"  "test-client" "$BACKEND_IP" "80" "backend" "fail"
test_connectivity "$NAMESPACE"  "test-client" "$DATABASE_IP" "80" "database" "fail"

# Test 3: Allow Traffic to Frontend Only
echo
echo -e "${BLUE}=== TEST 3: Allow Traffic to Frontend Only ===${NC}"
echo "Creating policy to allow traffic only to frontend"

apply_policy "$(cat <<EOF
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-to-frontend
  namespace: $NAMESPACE
spec:
  podSelector:
    matchLabels:
      app: frontend
  policyTypes:
  - Ingress
  ingress:
  - from:
    - podSelector: {}
    ports:
    - protocol: TCP
      port: 80
EOF
)" "allow-to-frontend"

test_connectivity "$NAMESPACE"  "test-client" "$FRONTEND_IP" "80" "frontend" "success"
test_connectivity "$NAMESPACE"  "test-client" "$BACKEND_IP" "80" "backend" "fail"
test_connectivity "$NAMESPACE"  "test-client" "$DATABASE_IP" "80" "database" "fail"

# Test 4: Create a Tiered Application Policy
echo
echo -e "${BLUE}=== TEST 4: Tiered Application Policy ===${NC}"
echo "Creating policies for multi-tier application flow"

apply_policy "$(cat <<EOF
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: backend-policy
  namespace: $NAMESPACE
spec:
  podSelector:
    matchLabels:
      app: backend
  policyTypes:
  - Ingress
  ingress:
  - from:
    - podSelector:
        matchLabels:
          app: frontend
    ports:
    - protocol: TCP
      port: 80
EOF
)" "backend-policy"

apply_policy "$(cat <<EOF
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: database-policy
  namespace: $NAMESPACE
spec:
  podSelector:
    matchLabels:
      app: database
  policyTypes:
  - Ingress
  ingress:
  - from:
    - podSelector:
        matchLabels:
          app: backend
    ports:
    - protocol: TCP
      port: 80
EOF
)" "database-policy"

test_connectivity "$NAMESPACE"  "test-client" "$FRONTEND_IP" "80" "frontend" "success"
test_connectivity "$NAMESPACE"  "test-client" "$BACKEND_IP" "80" "backend" "fail"
test_connectivity "$NAMESPACE"  "test-client" "$DATABASE_IP" "80" "database" "fail"

echo
echo -e "${BLUE}=== Installing curl in Frontend and Backend Pods ===${NC}"
install_curl_if_needed "frontend" "$NAMESPACE" 
install_curl_if_needed "backend" "$NAMESPACE" 

echo
echo -e "${BLUE}=== Testing Tier-to-Tier Communication ===${NC}"
echo -n "Testing frontend → backend: "
kubectl exec -n $NAMESPACE frontend -- curl -s --connect-timeout 3 http://$BACKEND_IP:80 > /dev/null
if [ $? -eq 0 ]; then
  echo -e "${GREEN}SUCCESS${NC}"
else
  echo -e "${RED}FAILED${NC} (Exit code: $?)"
fi

echo -n "Testing backend → database: "
kubectl exec -n $NAMESPACE backend -- curl -s --connect-timeout 3 http://$DATABASE_IP:80 > /dev/null
if [ $? -eq 0 ]; then
  echo -e "${GREEN}SUCCESS${NC}"
else
  echo -e "${RED}FAILED${NC} (Exit code: $?)"
fi

# Test 5: Label-specific Access
echo
echo -e "${BLUE}=== TEST 5: Label-specific Access ===${NC}"
echo "Creating policy to allow only specific labeled pods to database"

apply_policy "$(cat <<EOF
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: database-policy-updated
  namespace: $NAMESPACE
spec:
  podSelector:
    matchLabels:
      app: database
  policyTypes:
  - Ingress
  ingress:
  - from:
    - podSelector:
        matchLabels:
          app: backend
          tier: api
    ports:
    - protocol: TCP
      port: 80
EOF
)" "database-policy-updated"

# Create a different backend pod without the required tier label
echo "Creating another backend pod without the required label"
kubectl run backend2 --namespace $NAMESPACE --labels="app=backend,tier=different" --image=nginx

echo "Waiting for backend2 pod..."
kubectl wait --for=condition=Ready pod/backend2 -n $NAMESPACE --timeout="${POD_TIMEOUT}s"
install_curl_if_needed "backend2" "$NAMESPACE" 

echo
echo -e "${BLUE}=== Testing Label-specific Access ===${NC}"
echo -n "Testing backend (with tier=api) → database: "
kubectl exec -n $NAMESPACE backend -- curl -s --connect-timeout 3 http://$DATABASE_IP:80 > /dev/null || {
    echo -e "${RED}FAILED${NC} (Exit code: $?)"    
}
[ $? -eq 0 ] &&  echo -e "${GREEN}SUCCESS${NC}"

echo -n "Testing backend2 (with tier=different) → database: "
kubectl exec -n $NAMESPACE backend2 -- curl -s --connect-timeout 3 http://$DATABASE_IP:80 > /dev/null || {
    echo -e "${RED}FAILED (should be blocked)${NC}"   
}
[ $? -eq 0 ] && echo -e "${GREEN}BLOCKED (as expected)${NC}"

# Test 6: Egress Policy
echo
echo -e "${BLUE}=== TEST 6: Egress Policy ===${NC}"
echo "Creating policy to restrict outbound traffic from frontend"

apply_policy "$(cat <<EOF
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: frontend-egress-policy
  namespace: $NAMESPACE
spec:
  podSelector:
    matchLabels:
      app: frontend
  policyTypes:
  - Egress
  egress:
  - to:
    - podSelector:
        matchLabels:
          app: backend
    ports:
    - protocol: TCP
      port: 80
EOF
)" "frontend-egress-policy"

echo -n "Testing frontend → backend (allowed): "
kubectl exec -n $NAMESPACE frontend -- curl -s --connect-timeout 3 http://$BACKEND_IP:80 > /dev/null || {
    echo -e "${RED}FAILED${NC} (Exit code: $?)"
}
[ $? -eq 0 ] && echo -e "${GREEN}SUCCESS${NC}"

echo -n "Testing frontend → database (blocked): "
result=$(kubectl exec -n $NAMESPACE frontend -- curl -s --connect-timeout 3 http://$DATABASE_IP:80 > /dev/null 2>&1; echo $?)
if [ $result -ne 0 ]; then
  echo -e "${GREEN}BLOCKED (as expected)${NC}"
else
  echo -e "${RED}FAILED (should be blocked)${NC}"
fi

echo -n "Testing frontend → external site (blocked): "
result=$(kubectl exec -n $NAMESPACE frontend -- curl -s --connect-timeout 3 https://google.com > /dev/null 2>&1; echo $?)
if [ $result -ne 0 ]; then
  echo -e "${GREEN}BLOCKED (as expected)${NC}"
else
  echo -e "${RED}FAILED (should be blocked)${NC}"
fi

# Cleanup
echo
echo -e "${BLUE}=== CLEANUP ===${NC}"
read -p "Delete the $NAMESPACE namespace and all resources? (y/n): " -n 1 -r
echo
if [[ $REPLY =~ ^[Yy]$ ]]; then
  kubectl delete namespace $NAMESPACE || {
    echo -e "${YELLOW}Warning: Failed to delete namespace $NAMESPACE${NC}"
    echo "Try manually with: kubectl delete namespace $NAMESPACE"
  }
  [ $? -eq 0 ] && echo -e "${GREEN}Test namespace and all resources deleted.${NC}"
else
  echo "Resources preserved. To clean up later, run: kubectl delete namespace $NAMESPACE"
fi

echo
echo -e "${GREEN}${BOLD}Network Policy Testing Complete!${NC}"
echo -e "${CYAN}Check the results above to verify your network policies are working as expected.${NC}"