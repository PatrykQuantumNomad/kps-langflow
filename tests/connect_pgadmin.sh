#!/usr/bin/env bash

set -e  # Exit immediately if a command exits with a non-zero status
set -u  # Treat unset variables as an error
set -o pipefail  # Catch errors in piped commands

# Default values
NAMESPACE="kubert-langflow"
POD_NAME="postgresql-langflow-0"
TLS_SECRET_NAME="database-langflow-tls"
POSTGRES_USER=""  # Will be provided by user from Vault UI
POSTGRES_PASSWORD=""  # Will be provided by user from Vault UI
PORT=5432
PORT_FORWARD_TIMEOUT=3
PGADMIN_BASE_NAME="pgadmin4" 
PGADMIN_EMAIL="admin@example.com"
PGADMIN_PASSWORD="admin"
PGADMIN_PORT=5050
VERBOSE=true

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
    echo -e "${COLOR_CYAN}Usage: $0 [-n NAMESPACE] [-p POD_NAME] [-s TLS_SECRET_NAME] [-u USERNAME] [-P PASSWORD] [-t PORT_FORWARD_TIMEOUT] [-f PORT] [-a PGADMIN_EMAIL] [-w PGADMIN_PASSWORD] [-g PGADMIN_PORT] [-v]${COLOR_RESET}"
    echo ""
    echo -e "${COLOR_BOLD}Options:"
    echo -e "${COLOR_GREEN}  -n NAMESPACE${COLOR_RESET}             Kubernetes namespace (default: $NAMESPACE)"
    echo -e "${COLOR_GREEN}  -p POD_NAME${COLOR_RESET}              PostgreSQL pod name (default: $POD_NAME)"
    echo -e "${COLOR_GREEN}  -s TLS_SECRET_NAME${COLOR_RESET}       TLS certificates secret name (default: $TLS_SECRET_NAME)"
    echo -e "${COLOR_GREEN}  -u USERNAME${COLOR_RESET}              PostgreSQL username from Vault (required)"
    echo -e "${COLOR_GREEN}  -P PASSWORD${COLOR_RESET}              PostgreSQL password from Vault (required)"
    echo -e "${COLOR_GREEN}  -t PORT_FORWARD_TIMEOUT${COLOR_RESET}  Seconds to wait for port forwarding (default: $PORT_FORWARD_TIMEOUT)"
    echo -e "${COLOR_GREEN}  -f PORT${COLOR_RESET}                  Port to forward (default: $PORT)"
    echo -e "${COLOR_GREEN}  -a PGADMIN_EMAIL${COLOR_RESET}         pgAdmin email for login (default: $PGADMIN_EMAIL)"
    echo -e "${COLOR_GREEN}  -w PGADMIN_PASSWORD${COLOR_RESET}      pgAdmin password for login (default: $PGADMIN_PASSWORD)"
    echo -e "${COLOR_GREEN}  -g PGADMIN_PORT${COLOR_RESET}          Host port to map pgAdmin to (default: $PGADMIN_PORT)"
    echo -e "${COLOR_GREEN}  -v${COLOR_RESET}                       Enable verbose output"
    echo -e "${COLOR_GREEN}  -h${COLOR_RESET}                       Display this help message"
    exit 1
}

while getopts "n:p:s:u:P:t:f:a:w:g:vh" opt; do
    case $opt in
        n) NAMESPACE="$OPTARG" ;;
        p) POD_NAME="$OPTARG" ;;
        s) TLS_SECRET_NAME="$OPTARG" ;;
        u) POSTGRES_USER="$OPTARG" ;;
        P) POSTGRES_PASSWORD="$OPTARG" ;;
        t) PORT_FORWARD_TIMEOUT="$OPTARG" ;;
        f) PORT="$OPTARG" ;;
        a) PGADMIN_EMAIL="$OPTARG" ;;
        w) PGADMIN_PASSWORD="$OPTARG" ;;
        g) PGADMIN_PORT="$OPTARG" ;;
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

# Generate a unique container name with timestamp
TIMESTAMP=$(date +%Y%m%d%H%M%S)
PGADMIN_CONTAINER_NAME="${PGADMIN_BASE_NAME}_${TIMESTAMP}"

cleanup() {
    log "INFO" "Cleaning up temporary files and processes..."
    
    # Stop port forwarding if running
    if [[ -n "${PORT_FWD_PID:-}" ]]; then
        log_verbose "Terminating port-forwarding process: $PORT_FWD_PID"
        kill "$PORT_FWD_PID" 2>/dev/null || true
        # Wait for port-forwarding to terminate
        wait "$PORT_FWD_PID" 2>/dev/null || true
    fi
    
    # Stop and remove the container
    if docker ps -q -f "name=$PGADMIN_CONTAINER_NAME" | grep -q .; then
        log "INFO" "Stopping and removing pgAdmin container: $PGADMIN_CONTAINER_NAME"
        docker stop "$PGADMIN_CONTAINER_NAME" > /dev/null 2>&1 || true
        docker rm "$PGADMIN_CONTAINER_NAME" > /dev/null 2>&1 || true
    fi
    
    # Remove temporary files
    if [[ -d "$TEMP_DIR" ]]; then
        log_verbose "Removing temporary directory: $TEMP_DIR"
        rm -rf "$TEMP_DIR"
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
required_cmds=("kubectl" "base64" "nc" "docker")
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
if ! kubectl get secret -n "$NAMESPACE" "$TLS_SECRET_NAME" -o jsonpath="{.data.ca\.crt}" | base64 --decode > "$TEMP_DIR/server-ca.pem"; then
    log "ERROR" "Failed to extract CA certificate"
    exit 1
fi

log_verbose "Extracting client certificate"
if ! kubectl get secret -n "$NAMESPACE" "$TLS_SECRET_NAME" -o jsonpath="{.data.tls\.crt}" | base64 --decode > "$TEMP_DIR/server-cert.pem"; then
    log "ERROR" "Failed to extract client certificate"
    exit 1
fi

log_verbose "Extracting client key"
if ! kubectl get secret -n "$NAMESPACE" "$TLS_SECRET_NAME" -o jsonpath="{.data.tls\.key}" | base64 --decode > "$TEMP_DIR/server-key.pem"; then
    log "ERROR" "Failed to extract client key"
    exit 1
fi

log "INFO" "Setting file permissions for TLS keys..."
chmod 600 "$TEMP_DIR/server-key.pem"
chmod 644 "$TEMP_DIR/server-ca.pem" "$TEMP_DIR/server-cert.pem"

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

# Create servers.json file for Docker volume mount
log "INFO" "Creating servers.json file..."
SERVER_NAME="Kubernetes PostgreSQL (TLS) - $NAMESPACE"
SERVERS_JSON="$TEMP_DIR/servers.json"

cat > "$SERVERS_JSON" << EOF
{
    "Servers": {
        "1": {
            "Name": "$SERVER_NAME",
            "Group": "Kubernetes",
            "Host": "host.docker.internal",
            "Port": $PORT,
            "MaintenanceDB": "postgres",
            "Username": "$POSTGRES_USER",
            "Password": "$POSTGRES_PASSWORD",
            "SSLMode": "verify-ca",
            "SSLCert": "/pgadmin4/certs/server-cert.pem",
            "SSLKey": "/pgadmin4/certs/server-key.pem",
            "SSLRootCert": "/pgadmin4/certs/server-ca.pem",
            "SSLCompression": 0,
            "Timeout": 10
        }
    }
}
EOF

# Check if pgAdmin container is already running
if docker ps -q -f "name=$PGADMIN_BASE_NAME" | grep -q .; then
    log "INFO" "pgAdmin container is already running. Stopping..."
    docker ps -f "name=$PGADMIN_BASE_NAME" --format '{{.Names}}' | while read container_name; do
        log "INFO" "Stopping container: $container_name"
        docker stop "$container_name" || true
        docker rm "$container_name" || true
    done
fi

log "INFO" "Starting pgAdmin Docker container with name: $PGADMIN_CONTAINER_NAME"
docker run -d \
    --name "$PGADMIN_CONTAINER_NAME" \
    -p "$PGADMIN_PORT:80" \
    -e "PGADMIN_DEFAULT_EMAIL=$PGADMIN_EMAIL" \
    -e "PGADMIN_DEFAULT_PASSWORD=$PGADMIN_PASSWORD" \
    -e "PGADMIN_SERVER_JSON_FILE=/pgadmin4/servers.json" \
    -e "PGADMIN_CONFIG_MASTER_PASSWORD_REQUIRED=False" \
    -e "PGADMIN_CONFIG_ENHANCED_COOKIE_PROTECTION=False" \
    -e "PGADMIN_CONFIG_SERVER_MODE=False" \
    -v "$SERVERS_JSON:/pgadmin4/servers.json:ro" \
    -v "$TEMP_DIR:/pgadmin4/certs:ro" \
    --add-host="host.docker.internal:host-gateway" \
    dpage/pgadmin4:latest

# Wait for container to start
log "INFO" "Waiting for pgAdmin container to start..."
sleep 3

# Check if container started correctly
if ! docker ps -q -f "name=$PGADMIN_CONTAINER_NAME" | grep -q .; then
    log "ERROR" "pgAdmin container failed to start. Check Docker logs for details."
    log "ERROR" "You can run: docker logs $PGADMIN_CONTAINER_NAME"
    exit 1
fi

# Wait for pgAdmin web interface to be accessible
log "INFO" "Waiting for pgAdmin web interface to become available..."
PGADMIN_URL="http://localhost:$PGADMIN_PORT"
attempt=1
max_attempts=30
is_ready=false

while [ $attempt -le $max_attempts ]; do
    log_verbose "Attempt $attempt/$max_attempts: Checking if pgAdmin is ready..."
    
    # Use curl to check if the web interface is responding
    if curl -s --head --fail "$PGADMIN_URL" > /dev/null 2>&1; then
        log "INFO" "pgAdmin is now ready!"
        is_ready=true
        break
    fi
    
    sleep 2
    attempt=$((attempt+1))
done

if [ "$is_ready" = false ]; then
    log "WARN" "pgAdmin web interface did not become available within expected time."
    log "INFO" "Container is still running but may not be fully initialized."
    log "INFO" "Check container logs with: docker logs $PGADMIN_CONTAINER_NAME"
fi

# Function to open browser based on OS
open_browser() {
    local url="$1"
    
    if [[ "$OSTYPE" == "darwin"* ]]; then
        # macOS
        open "$url"
    elif [[ "$OSTYPE" == "linux-gnu"* ]]; then
        # Linux
        if command -v xdg-open > /dev/null; then
            xdg-open "$url"
        elif command -v gnome-open > /dev/null; then
            gnome-open "$url"
        else
            log "WARN" "Could not detect a way to open browser on this Linux system."
            return 1
        fi
    elif [[ "$OSTYPE" == "msys" || "$OSTYPE" == "win32" ]]; then
        # Windows with Git Bash/MinGW
        start "$url"
    else
        log "WARN" "Unsupported operating system for automatic browser opening."
        return 1
    fi
    
    return 0
}

# Open browser to pgAdmin with auto-login
if [ "$is_ready" = true ]; then
    # Create a basic auth URL for automatic login
    # Format the credentials as username:password
    auth_creds="$PGADMIN_EMAIL:$PGADMIN_PASSWORD"
    # Base64 encode the credentials
    encoded_creds=$(echo -n "$auth_creds" | base64)
    # Construct the full URL with basic auth
    PGADMIN_AUTO_LOGIN_URL="http://$encoded_creds@localhost:$PGADMIN_PORT"
    
    log "INFO" "Opening browser with automatic login to pgAdmin..."
    if ! open_browser "$PGADMIN_AUTO_LOGIN_URL"; then
        log "INFO" "Please manually open a browser to: ${COLOR_BOLD}$PGADMIN_URL${COLOR_RESET}"
        log "INFO" "Login with:"
        log "INFO" "   • Email: ${COLOR_BOLD}$PGADMIN_EMAIL${COLOR_RESET}"
        log "INFO" "   • Password: ${COLOR_BOLD}$PGADMIN_PASSWORD${COLOR_RESET}"
    fi
else
    log "INFO" "You can manually navigate to: ${COLOR_BOLD}$PGADMIN_URL${COLOR_RESET} when the service is ready"
    log "INFO" "Login with:"
    log "INFO" "   • Email: ${COLOR_BOLD}$PGADMIN_EMAIL${COLOR_RESET}"
    log "INFO" "   • Password: ${COLOR_BOLD}$PGADMIN_PASSWORD${COLOR_RESET}"
fi

log "INFO" "${COLOR_BOLD}Connection configuration complete!${COLOR_RESET}"
log "INFO" "pgAdmin is now running and configured with your PostgreSQL server."
log "INFO" ""
log "INFO" "Access pgAdmin at: ${COLOR_BOLD}http://localhost:$PGADMIN_PORT${COLOR_RESET}"
log "INFO" "Login credentials:"
log "INFO" "   • Email: ${COLOR_BOLD}$PGADMIN_EMAIL${COLOR_RESET}"
log "INFO" "   • Password: ${COLOR_BOLD}$PGADMIN_PASSWORD${COLOR_RESET}"
log "INFO" ""
log "INFO" "Your PostgreSQL server should be automatically visible in the browser panel:"
log "INFO" "   • Server: ${COLOR_BOLD}$SERVER_NAME${COLOR_RESET}"
log "INFO" ""
log "INFO" "${COLOR_YELLOW}Important Notes:${COLOR_RESET}"
log "INFO" "1. The pgAdmin container will be automatically removed when this script exits"
log "INFO" "2. To keep using pgAdmin, keep this terminal open"
log "INFO" "3. Container name: ${COLOR_BOLD}$PGADMIN_CONTAINER_NAME${COLOR_RESET}"
log "INFO" ""
log "INFO" "Press Ctrl+C to stop port forwarding and clean up..."

# Wait for user input or process termination
wait $PORT_FWD_PID