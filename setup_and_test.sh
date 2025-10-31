#!/bin/bash

# Splunk Enterprise Docker Setup and Test Script
# Intelligent setup with password detection and container reuse

set -e  # Exit on error

CONTAINER_NAME="splunk-enterprise"
SPLUNK_PORT=8000
SYSLOG_PORT=514
ENV_FILE=".env"

# Colors for output
RED='\033[0;31m'
YELLOW='\033[1;33m'
GREEN='\033[0;32m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

echo "========================================="
echo "Splunk Enterprise Setup & Test"
echo "========================================="
echo ""

# Validates password meets Splunk's complexity requirements:
# - Minimum 8 characters
# - At least one uppercase letter (A-Z)
# - At least one lowercase letter (a-z)
# - At least one number (0-9)
# - At least one special character (!@#$%^&*, etc.)
# Returns 0 if password is valid, 1 if invalid
validate_password() {
    local password=$1
    local length=${#password}

    if [ $length -lt 8 ]; then
        return 1
    fi

    # Check for uppercase, lowercase, number, and special character
    if [[ "$password" =~ [A-Z] ]] && \
       [[ "$password" =~ [a-z] ]] && \
       [[ "$password" =~ [0-9] ]] && \
       [[ "$password" =~ [^a-zA-Z0-9] ]]; then
        return 0
    else
        return 1
    fi
}

# [1/8] Check if Docker is running
echo "[1/8] Checking Docker..."
if ! docker info > /dev/null 2>&1; then
    echo -e "${RED}ERROR: Docker is not running. Please start Docker Desktop.${NC}"
    exit 1
fi
echo -e "${GREEN}✓ Docker is running${NC}"
echo ""

# Detect M1/ARM architecture and warn about performance
ARCH=$(uname -m)
if [[ "$ARCH" == "arm64" ]] || [[ "$ARCH" == "aarch64" ]]; then
    echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${BLUE}  Apple Silicon (M1/M2/M3) Mac Detected${NC}"
    echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo ""
    echo -e "${YELLOW}⚠️  Performance Note:${NC}"
    echo "  • Splunk has no native ARM support (x86-64 only)"
    echo "  • Your Mac uses Rosetta 2 emulation for x86 apps"
    echo "  • Expected startup: ${YELLOW}5-10 minutes${NC} (vs 2-3 on Intel)"
    echo "  • High CPU usage (200-2000%) during startup is ${GREEN}normal${NC}"
    echo ""
    echo -e "${BLUE}💡 Optimization Tips:${NC}"
    echo ""
    echo "  1️⃣  Enable Docker Desktop Rosetta 2 (10-20% faster):"
    echo "     → Docker Desktop > Settings > Features in development"
    echo "     → Enable 'Use Rosetta for x86/amd64 emulation'"
    echo "     → Restart Docker Desktop"
    echo ""
    echo "  2️⃣  Increase Docker resources (20-30% faster):"
    echo "     → Docker Desktop > Settings > Resources"
    echo "     → CPUs: 4-6 cores  |  Memory: 8-12GB"
    echo "     → Click 'Apply & Restart'"
    echo ""
    echo "  3️⃣  Use container reuse for subsequent runs:"
    echo "     → Run this script again and choose [S]tart existing"
    echo "     → Restarts are ${GREEN}much faster${NC} than fresh installs"
    echo ""
    echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo ""
    echo -n "Press Enter to continue..."
    read
    echo ""
fi

# [2/8] Password Detection and Setup
# Strategy: Auto-detect .env file, prompt if missing, validate requirements
# This allows flexible password management while ensuring security
# Flow: Check .env → Use if valid → Prompt if missing/invalid → Validate → Save for reuse
echo "[2/8] Checking password configuration..."

if [ -f "$ENV_FILE" ]; then
    # Read password from .env file
    SPLUNK_PASSWORD=$(grep "^SPLUNK_PASSWORD=" "$ENV_FILE" | cut -d'=' -f2)

    if [ -z "$SPLUNK_PASSWORD" ]; then
        echo -e "${YELLOW}⚠ .env file exists but SPLUNK_PASSWORD not found${NC}"
        SPLUNK_PASSWORD=""
    else
        echo -e "${GREEN}✓ Using password from .env file${NC}"
    fi
else
    echo -e "${YELLOW}⚠ No .env file found${NC}"
    SPLUNK_PASSWORD=""
fi

# Prompt for password if not found or invalid
if [ -z "$SPLUNK_PASSWORD" ]; then
    echo ""
    echo "Enter Splunk admin password (or press Enter for default 'Change@123!'):"
    echo "Requirements: 8+ chars, uppercase, lowercase, number, special character"
    echo -n "Password: "
    read -r user_password

    if [ -z "$user_password" ]; then
        SPLUNK_PASSWORD="Change@123!"
        echo -e "${BLUE}Using default password: Change@123!${NC}"
    else
        if validate_password "$user_password"; then
            SPLUNK_PASSWORD="$user_password"
            # Save to .env file
            echo "SPLUNK_PASSWORD=$SPLUNK_PASSWORD" > "$ENV_FILE"
            echo "SPLUNK_HEC_TOKEN=$(openssl rand -hex 32)" >> "$ENV_FILE"
            echo -e "${GREEN}✓ Password saved to .env file${NC}"
        else
            echo -e "${RED}ERROR: Password does not meet requirements${NC}"
            echo "Required: 8+ chars, uppercase, lowercase, number, special character"
            exit 1
        fi
    fi
fi
echo ""

# [3/8] Check for existing container and volumes
echo "[3/8] Checking for existing Splunk installation..."

CONTAINER_EXISTS=false
CONTAINER_RUNNING=false
VOLUMES_EXIST=false

# Check if container exists
if docker ps -a --format '{{.Names}}' | grep -q "^${CONTAINER_NAME}$"; then
    CONTAINER_EXISTS=true

    # Check if container is running
    if docker ps --format '{{.Names}}' | grep -q "^${CONTAINER_NAME}$"; then
        CONTAINER_RUNNING=true
        echo -e "${BLUE}ℹ Existing container found (running)${NC}"
    else
        echo -e "${BLUE}ℹ Existing container found (stopped)${NC}"
    fi

    # Get current image info
    CURRENT_IMAGE=$(docker inspect --format='{{.Config.Image}}' $CONTAINER_NAME 2>/dev/null || echo "unknown")
    echo "  Current image: $CURRENT_IMAGE"
fi

# Check if volumes exist
if docker volume ls --format '{{.Name}}' | grep -q "splunk"; then
    VOLUMES_EXIST=true
    VOLUME_COUNT=$(docker volume ls --format '{{.Name}}' | grep -c "splunk" || echo "0")
    echo -e "${BLUE}ℹ Found $VOLUME_COUNT Splunk volume(s) with existing data${NC}"
fi

# Offer options if existing installation detected
# [S] Start: Quick restart of existing container (completes in seconds)
# [R] Recreate: Rebuild container while keeping data (takes 2-10 minutes)
# [C] Clean: Fresh install, removes all data (takes 2-10 minutes, permanent data loss)
if [ "$CONTAINER_EXISTS" = true ] || [ "$VOLUMES_EXIST" = true ]; then
    echo ""
    echo "What would you like to do?"
    echo "  [S] Start existing container (preserves all data)"
    echo "  [R] Recreate container (same version, preserves data)"
    echo "  [C] Clean install (removes all data - fresh start)"
    echo "  [Q] Quit"
    echo ""
    echo -n "Choice [S/R/C/Q]: "
    read -r choice

    # Convert to lowercase (bash 3.x compatible)
    choice=$(echo "$choice" | tr '[:upper:]' '[:lower:]')

    case $choice in
        s)
            if [ "$CONTAINER_RUNNING" = true ]; then
                echo -e "${GREEN}✓ Container is already running${NC}"
            else
                echo "Starting existing container..."
                docker compose start
                echo -e "${GREEN}✓ Container started${NC}"
            fi

            # Skip to testing phase
            echo ""
            echo "Skipping to data verification..."
            SKIP_STARTUP=true
            ;;
        r)
            echo "Recreating container (preserving data)..."
            docker compose down
            docker compose up -d
            SKIP_STARTUP=false
            ;;
        c)
            echo -e "${YELLOW}⚠ WARNING: This will delete all Splunk data!${NC}"
            echo -n "Are you sure? (type 'yes' to confirm): "
            read -r confirm

            if [ "$confirm" = "yes" ]; then
                echo "Performing clean installation..."
                docker compose down -v
                SKIP_STARTUP=false
            else
                echo "Cancelled."
                exit 0
            fi
            ;;
        q)
            echo "Cancelled."
            exit 0
            ;;
        *)
            echo -e "${RED}Invalid choice. Exiting.${NC}"
            exit 1
            ;;
    esac
else
    echo -e "${GREEN}✓ No existing installation found - proceeding with fresh install${NC}"
    SKIP_STARTUP=false
fi
echo ""

# [4/8] Start Splunk (if needed)
if [ "$SKIP_STARTUP" != true ]; then
    echo "[4/8] Starting Splunk Enterprise..."
    echo "This may require sudo password for port 514..."

    sudo docker compose up -d

    echo "Waiting for Splunk to start (this takes 2-3 minutes on Intel, 5-10 minutes on M1)..."
    echo "Waiting for 'Ansible playbook complete' message..."
    echo ""

    # Wait for Splunk to be ready
    # MAX_WAIT is 10 minutes to accommodate M1 Mac emulation overhead
    # Intel Macs typically complete in 2-3 minutes
    # M1 Macs using Rosetta 2 x86 emulation can take 5-10 minutes
    COUNTER=0
    MAX_WAIT=600  # 10 minutes
    STARTUP_FAILED=false

    while [ $COUNTER -lt $MAX_WAIT ]; do
        LOGS=$(docker logs $CONTAINER_NAME 2>&1)

        # Check for success
        if echo "$LOGS" | grep -q "Ansible playbook complete"; then
            echo ""
            echo -e "${GREEN}✓ Splunk is ready!${NC}"
            break
        fi

        # Check for license acceptance failure
        if echo "$LOGS" | grep -q "License not accepted"; then
            echo ""
            echo -e "${RED}✗ ERROR: Splunk license terms not accepted${NC}"
            echo ""
            echo "Your docker-compose.yml should have these environment variables:"
            echo "  - SPLUNK_START_ARGS=--accept-license"
            echo "  - SPLUNK_GENERAL_TERMS=--accept-sgt-current-at-splunk-com"
            echo ""
            STARTUP_FAILED=true
            break
        fi

        # Check for KVStore upgrade failure
        if echo "$LOGS" | grep -q "KVStore version upgrade precheck FAILED"; then
            echo ""
            echo -e "${RED}✗ ERROR: KVStore upgrade precheck failed${NC}"
            echo ""
            echo "This happens when upgrading from older Splunk versions."
            echo "Solutions:"
            echo "  1. Clean install: Restart script and choose [C]"
            echo "  2. Disable KVStore: ./handle_upgrade.sh --disable-kvstore"
            echo ""
            STARTUP_FAILED=true
            break
        fi

        # Check for other Ansible failures
        if echo "$LOGS" | grep -q "FAILED - RETRYING.*Start Splunk via CLI" && [ $COUNTER -gt 120 ]; then
            echo ""
            echo -e "${YELLOW}⚠ WARNING: Splunk CLI start is retrying...${NC}"
        fi

        sleep 5
        COUNTER=$((COUNTER + 5))
        echo -n "."
    done

    if [ $COUNTER -ge $MAX_WAIT ] && [ "$STARTUP_FAILED" = false ]; then
        echo ""
        echo -e "${RED}ERROR: Splunk did not start within $MAX_WAIT seconds${NC}"
        echo "Check logs with: docker logs $CONTAINER_NAME"
        exit 1
    fi

    if [ "$STARTUP_FAILED" = true ]; then
        exit 1
    fi
    echo ""
fi

# [5/8] Configure syslog UDP input (port $SYSLOG_PORT)
# Note: Configuration happens AFTER Splunk startup completes
# This ensures the Splunk REST API is ready to accept configuration changes
# Attempting configuration before "Ansible playbook complete" would fail
echo "[5/8] Configuring syslog UDP input (port $SYSLOG_PORT)..."

# Check if input already exists
EXISTING_INPUTS=$(docker exec -u splunk $CONTAINER_NAME \
    /opt/splunk/bin/splunk list udp -auth admin:$SPLUNK_PASSWORD 2>&1 || echo "")

if echo "$EXISTING_INPUTS" | grep -q "514"; then
    echo -e "${GREEN}✓ Syslog input already configured${NC}"
else
    docker exec -u splunk $CONTAINER_NAME \
        /opt/splunk/bin/splunk add udp $SYSLOG_PORT \
        -sourcetype syslog \
        -resolvehost true \
        -auth admin:$SPLUNK_PASSWORD > /dev/null 2>&1 && \
    echo -e "${GREEN}✓ Syslog input configured${NC}" || \
    echo -e "${YELLOW}⚠ Warning: Could not configure syslog input${NC}"
fi
echo ""

# [6/8] Verify configuration
echo "[6/8] Verifying syslog configuration..."
if docker exec -u splunk $CONTAINER_NAME \
    /opt/splunk/bin/splunk list udp -auth admin:$SPLUNK_PASSWORD 2>&1 | grep -q "$SYSLOG_PORT"; then
    echo -e "${GREEN}✓ Syslog UDP port $SYSLOG_PORT is listening${NC}"
else
    echo -e "${YELLOW}WARNING: Could not verify syslog configuration${NC}"
fi
echo ""

# [7/8] Send test data
echo "[7/8] Sending test syslog messages..."
sleep 2  # Brief pause to ensure syslog input is fully ready

HOSTNAME=$(hostname -s)
for i in {1..5}; do
    timestamp=$(date '+%b %d %H:%M:%S')
    case $i in
        1) msg="<134>$timestamp $HOSTNAME security-test: Authentication successful - User admin login from 192.168.1.100" ;;
        2) msg="<134>$timestamp $HOSTNAME firewall-test: Blocked connection attempt to port 22 from 10.0.0.50" ;;
        3) msg="<134>$timestamp $HOSTNAME web-server: HTTP GET /admin from suspicious IP 203.0.113.42" ;;
        4) msg="<134>$timestamp $HOSTNAME alert-test: Multiple failed login attempts detected for user root" ;;
        5) msg="<134>$timestamp $HOSTNAME network-ids: Potential port scan detected from 192.168.100.50" ;;
    esac
    echo "$msg" | nc -u -w 1 localhost $SYSLOG_PORT
    echo "  ✓ Sent test message $i/5"
    sleep 1
done
echo ""

# [8/8] Verify data in Splunk
echo "[8/8] Verifying data ingestion..."
echo "Waiting 10 seconds for data to be indexed..."
sleep 10

# Use Splunk's REST API to search for test data
SEARCH_RESULT=$(docker exec -u splunk $CONTAINER_NAME \
    /opt/splunk/bin/splunk search "index=main sourcetype=syslog | stats count" \
    -auth admin:$SPLUNK_PASSWORD -maxout 1 2>&1 | grep -o '[0-9]\+' | head -1 || echo "0")

if [ "$SEARCH_RESULT" -gt 0 ]; then
    echo -e "${GREEN}✓ SUCCESS: Found $SEARCH_RESULT syslog events in Splunk!${NC}"
else
    echo -e "${YELLOW}⚠ WARNING: No events found yet (they may still be indexing)${NC}"
fi
echo ""

# Final summary
echo "========================================="
echo "Setup Complete!"
echo "========================================="
echo ""
echo "Splunk Web UI: http://localhost:$SPLUNK_PORT"
echo "Username: admin"
echo "Password: $SPLUNK_PASSWORD"
echo ""
echo "To search for the test data, goto search and type:"
echo "  index=main sourcetype=syslog"
echo ""
echo "To send more test data:"
echo "  ./test_syslog.sh"
echo ""
echo "To stop Splunk:"
echo "  docker compose down"
echo ""
echo "To completely remove (including data):"
echo "  docker compose down -v"
echo ""
