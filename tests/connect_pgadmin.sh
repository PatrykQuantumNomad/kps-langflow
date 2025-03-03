#!/bin/bash

set -e  # Exit immediately if a command exits with a non-zero status
set -u  # Treat unset variables as an error
set -o pipefail  # Catch errors in piped commands

# Default values (can be overridden with arguments)
NAMESPACE="kubert-langflow"
POD_NAME="postgresql-langflow-0"
TLS_SECRET_NAME="database-langflow-tls"
POSTGRES_USER=""  # Will be provided by user from Vault UI
POSTGRES_PASSWORD=""  # Will be provided by user from Vault UI
PORT=5432
PORT_FORWARD_TIMEOUT=3
VERBOSE=false

# Color codes
COLOR_RED="\033[0;31m"
COLOR_GREEN="\033[0;32m"
COLOR_YELLOW="\033[0;33m"
COLOR_BLUE="\033[0;34m"
COLOR_MAGENTA="\033[0;35m"
COLOR_CYAN="\033[0;36m"
COLOR_RESET="\033[0m"
COLOR_BOLD="\033[1m"

# Parse command-line arguments
usage() {
    echo -e "${COLOR_CYAN}Usage: $0 [-n NAMESPACE] [-p POD_NAME] [-s TLS_SECRET_NAME] [-u USERNAME] [-P PASSWORD] [-t PORT_FORWARD_TIMEOUT] [-v]${COLOR_RESET}"
    echo ""
    echo -e "${COLOR_BOLD}Options:"
    echo -e "${COLOR_GREEN}  -n NAMESPACE${COLOR_RESET}             Kubernetes namespace (default: $NAMESPACE)"
    echo -e "${COLOR_GREEN}  -p POD_NAME${COLOR_RESET}              PostgreSQL pod name (default: $POD_NAME)"
    echo -e "${COLOR_GREEN}  -s TLS_SECRET_NAME${COLOR_RESET}       TLS certificates secret name (default: $TLS_SECRET_NAME)"
    echo -e "${COLOR_GREEN}  -u USERNAME${COLOR_RESET}              PostgreSQL username from Vault (required)"
    echo -e "${COLOR_GREEN}  -P PASSWORD${COLOR_RESET}              PostgreSQL password from Vault (required)"
    echo -e "${COLOR_GREEN}  -t PORT_FORWARD_TIMEOUT${COLOR_RESET}  Seconds to wait for port forwarding (default: $PORT_FORWARD_TIMEOUT)"
    echo -e "${COLOR_GREEN}  -f PORT${COLOR_RESET}                  Port to forward (default: $PORT)"
    echo -e "${COLOR_GREEN}  -v${COLOR_RESET}                       Enable verbose output"
    echo -e "${COLOR_GREEN}  -h${COLOR_RESET}                       Display this help message"
    exit 1
}

while getopts "n:p:s:u:P:t:f:vh" opt; do
    case $opt in
        n) NAMESPACE="$OPTARG" ;;
        p) POD_NAME="$OPTARG" ;;
        s) TLS_SECRET_NAME="$OPTARG" ;;
        u) POSTGRES_USER="$OPTARG" ;;
        P) POSTGRES_PASSWORD="$OPTARG" ;;
        t) PORT_FORWARD_TIMEOUT="$OPTARG" ;;
        f) PORT="$OPTARG" ;;
        v) VERBOSE=true ;;
        h) usage ;;
        *) usage ;;
    esac
done

# Log function with timestamp and optional verbose mode
log() {
    local level="$1"
    local message="$2"
    local timestamp=$(date +"%Y-%m-%d %H:%M:%S")
    local color=""

    case "$level" in
        "INFO") color="$COLOR_GREEN" ;;
        "ERROR") color="$COLOR_RED" ;;
        "WARN") color="$COLOR_YELLOW" ;;
        "DEBUG") color="$COLOR_BLUE" ;;
        *) color="$COLOR_RESET" ;;
    esac
    
    # Always show errors and info
    if [[ "$level" == "ERROR" ]] || [[ "$level" == "INFO" ]] || [[ "$VERBOSE" == "true" ]]; then
        echo -e "[$timestamp] [${color}$level${COLOR_RESET}] $message"
    fi
}

log_verbose() {
    if [[ "$VERBOSE" == "true" ]]; then
        log "DEBUG" "$1"
    fi
}

# Check for required credentials
if [[ -z "$POSTGRES_USER" || -z "$POSTGRES_PASSWORD" ]]; then
    log "ERROR" "PostgreSQL username and password are required."    
    usage
fi

log "INFO" "Starting PostgreSQL connection script"
log_verbose "Using namespace: $NAMESPACE"
log_verbose "Using pod: $POD_NAME"
log_verbose "Using TLS secret: $TLS_SECRET_NAME"
log_verbose "Using username: $POSTGRES_USER"

TEMP_DIR=$(mktemp -d)

# Ensure temp directories exist
if [[ ! -d "$TEMP_DIR" ]]; then
    log "ERROR" "Failed to create temporary directory"
    exit 1
fi

cleanup() {
    log "INFO" "Cleaning up temporary files and processes..."
    if [[ -n "${PORT_FWD_PID:-}" ]]; then
        log_verbose "Terminating port-forwarding process: $PORT_FWD_PID"
        kill "$PORT_FWD_PID" 2>/dev/null || true
        # Wait for port-forwarding to terminate
        wait "$PORT_FWD_PID" 2>/dev/null || true
    fi
    
    # Remove temporary files
    if [[ -d "$TEMP_DIR" ]]; then
        log_verbose "Removing temporary directory: $TEMP_DIR"
        rm -rf "$TEMP_DIR"
    fi
    
    # Clean up pgpass file
    if [[ -f "$HOME/.pgpass" ]]; then
        log_verbose "Removing pgpass file"
        rm -f "$HOME/.pgpass"
    fi
        
    log "INFO" "Cleanup completed"
}

# Handle signals
handle_signal() {
    log "INFO" "Received signal to terminate"
    exit 0  # This will trigger the cleanup function via trap
}

# Register cleanup on script exit
trap cleanup EXIT
# Register signal handlers
trap handle_signal INT TERM HUP

# Check for required commands
required_cmds=("kubectl" "base64" "nc")
for cmd in "${required_cmds[@]}"; do
    if ! command -v "$cmd" &> /dev/null; then
        log "ERROR" "Required command not found: $cmd"
        log "INFO" "Please install $cmd before running this script"
        exit 1
    fi
done

# Check if namespace exists
log_verbose "Checking if namespace $NAMESPACE exists"
if ! kubectl get namespace "$NAMESPACE" &> /dev/null; then
    log "ERROR" "Namespace $NAMESPACE does not exist"
    exit 1
fi

# Check if pod exists
log_verbose "Checking if pod $POD_NAME exists in namespace $NAMESPACE"
if ! kubectl get pod -n "$NAMESPACE" "$POD_NAME" &> /dev/null; then
    log "ERROR" "Pod $POD_NAME does not exist in namespace $NAMESPACE"
    exit 1
fi

# Check if TLS secret exists
log_verbose "Checking if TLS secret $TLS_SECRET_NAME exists in namespace $NAMESPACE"
if ! kubectl get secret -n "$NAMESPACE" "$TLS_SECRET_NAME" &> /dev/null; then
    log "ERROR" "TLS secret $TLS_SECRET_NAME does not exist in namespace $NAMESPACE"
    exit 1
fi

log "INFO" "Extracting TLS certificates..."
if ! kubectl get secret -n "$NAMESPACE" "$TLS_SECRET_NAME" -o jsonpath="{.data.ca\.crt}" | base64 --decode > "$TEMP_DIR/ca.crt"; then
    log "ERROR" "Failed to extract CA certificate"
    exit 1
fi

log_verbose "Extracting client certificate"
if ! kubectl get secret -n "$NAMESPACE" "$TLS_SECRET_NAME" -o jsonpath="{.data.tls\.crt}" | base64 --decode > "$TEMP_DIR/client.crt"; then
    log "ERROR" "Failed to extract client certificate"
    exit 1
fi

log_verbose "Extracting client key"
if ! kubectl get secret -n "$NAMESPACE" "$TLS_SECRET_NAME" -o jsonpath="{.data.tls\.key}" | base64 --decode > "$TEMP_DIR/client.key"; then
    log "ERROR" "Failed to extract client key"
    exit 1
fi

log "INFO" "Setting file permissions for TLS keys..."
chmod 600 "$TEMP_DIR/client.key" "$TEMP_DIR/ca.crt" "$TEMP_DIR/client.crt"

log "INFO" "Starting port-forwarding..."
kubectl port-forward -n "$NAMESPACE" "$POD_NAME" "$PORT:$PORT" &
PORT_FWD_PID=$!

log_verbose "Port forwarding PID: $PORT_FWD_PID"
log "INFO" "Waiting $PORT_FORWARD_TIMEOUT seconds for port forwarding to start..."
sleep "$PORT_FORWARD_TIMEOUT"

if ! ps -p $PORT_FWD_PID > /dev/null; then
    log "ERROR" "Port forwarding failed to start"
    exit 1
fi

# Test connection
log "INFO" "Testing connection..."
NC_TEST=$(nc -z localhost $PORT 2>&1 || true)
if ! nc -z localhost $PORT >/dev/null 2>&1; then
    log "ERROR" "Cannot connect to PostgreSQL on localhost:$PORT. Port forwarding may have failed."
    log "ERROR" "Error: $NC_TEST"
    exit 1
fi

mkdir -p outputs

IMPORT_FILE="outputs/pgadmin-import-$NAMESPACE.json"
log "INFO" "Creating pgAdmin 4 server import file at $IMPORT_FILE..."

cat > "$IMPORT_FILE" <<EOF
{
    "Servers": {
        "1": {
            "Name": "Kubernetes PostgreSQL (TLS) - $NAMESPACE",
            "Group": "Kubernetes",
            "Host": "localhost",
            "Port": $PORT,
            "MaintenanceDB": "postgres",
            "Username": "$POSTGRES_USER",
            "SSLMode": "verify-ca",
            "SSLCert": "$TEMP_DIR/client.crt",
            "SSLKey": "$TEMP_DIR/client.key",
            "SSLRootCert": "$TEMP_DIR/ca.crt"
        }
    }
}
EOF

log "INFO" "Storing PostgreSQL password for pgAdmin..."
echo "localhost:$PORT:*:$POSTGRES_USER:$POSTGRES_PASSWORD" > "$HOME/.pgpass"
chmod 600 "$HOME/.pgpass"

log "INFO" "Launching pgAdmin 4..."
if [[ "$OSTYPE" == "darwin"* ]]; then
    open -a "pgAdmin 4"
else
    pgadmin4 &
fi

log "INFO" "Connection configuration complete!"
log "INFO" "Connection details:"
log "INFO" "   • Name: Kubernetes PostgreSQL (TLS) - $NAMESPACE"
log "INFO" "   • Host: localhost"
log "INFO" "   • Port: $PORT"
log "INFO" "   • Username: $POSTGRES_USER"
log "INFO" "   • SSL Mode: verify-ca"
log "INFO" "Import Instructions:"
log "INFO" "   1. In pgAdmin 4, right-click on 'Servers' in the browser panel"
log "INFO" "   2. Select 'Import/Export Servers...'"
log "INFO" "   3. Choose 'Import' and select this file: $(pwd)/$IMPORT_FILE"
log "INFO" "   4. Click 'Next' and then 'Finish'"
log "INFO" "   5. Enter the password when prompted"
log "INFO" ""
log "INFO" "Press Ctrl+C to stop port forwarding and clean up..."

# Wait for user input or process termination
wait $PORT_FWD_PID