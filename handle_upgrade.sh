#!/bin/bash

# Splunk Upgrade Handler Script
#
# Purpose: Detects and resolves common issues when upgrading Splunk versions
#
# When to use this script:
#   - After running 'docker compose up -d' and Splunk fails to start
#   - When you see "KVStore upgrade precheck FAILED" in logs
#   - When upgrading from Splunk 9.3.x to 9.4.x or newer
#   - When reusing volumes from an older Splunk installation
#
# What is KVStore?
#   KVStore is Splunk's internal MongoDB database used for:
#   - Collections (lookup tables for enrichment)
#   - App configurations and state management
#   - Search head clustering coordination
#   - Saved searches, reports, and dashboards
#   - Knowledge objects (macros, field extractions)
#
# Common Issue: KVStore Upgrade Failure
#   Newer Splunk versions (9.4+) require MongoDB 4.2+ which needs AVX CPU instruction support.
#   Symptoms:
#     - Container starts but immediately stops
#     - Error: "KVStore version upgrade precheck FAILED"
#     - Error: "isSupportedArchitecture=0"
#   Affected systems:
#     - M1/M2/M3 Macs (ARM architecture, even with emulation)
#     - Older Intel CPUs without AVX support
#     - Virtual machines with limited CPU feature passthrough
#
# Solutions Provided:
#   --clean              Remove all data and start fresh (data loss!)
#   --disable-kvstore    Disable KVStore (limited features, see below)
#   --edit-compose       Auto-edit docker-compose files to disable KVStore
#
# Side effects of disabling KVStore:
#   ✗ Collections/lookups won't work (data enrichment disabled)
#   ✗ Some apps may not function properly (check app requirements)
#   ✗ Search head clustering unavailable
#   ✗ Saved searches may not persist across restarts
#   ✓ Basic log searching still works (syslog, file monitoring)
#   ✓ Data ingestion continues normally
#   ✓ Web UI remains functional for searches
#
# Usage Examples:
#   ./handle_upgrade.sh                    # Diagnostic mode (checks for issues)
#   ./handle_upgrade.sh --clean            # Fresh install (removes all data)
#   ./handle_upgrade.sh --disable-kvstore  # Disable KVStore, manual edit required
#   ./handle_upgrade.sh --edit-compose     # Auto-edit compose files

set -e

CONTAINER_NAME="splunk-enterprise"

echo "========================================="
echo "Splunk Upgrade/Issue Handler"
echo "========================================="
echo ""

# Colors for output
RED='\033[0;31m'
YELLOW='\033[1;33m'
GREEN='\033[0;32m'
NC='\033[0m' # No Color

# Check if Docker is running
echo "[1/5] Checking Docker..."
if ! docker info > /dev/null 2>&1; then
    echo -e "${RED}ERROR: Docker is not running. Please start Docker Desktop.${NC}"
    exit 1
fi
echo -e "${GREEN}✓ Docker is running${NC}"
echo ""

# Check for existing volumes
echo "[2/5] Checking for existing Splunk volumes..."
VOLUMES=$(docker volume ls --format '{{.Name}}' | grep -i splunk || true)

if [ -z "$VOLUMES" ]; then
    echo -e "${GREEN}✓ No existing volumes found - clean installation${NC}"
    echo ""
    echo "You can proceed with: sudo docker compose up -d"
    exit 0
fi

echo -e "${YELLOW}⚠ Found existing Splunk volumes:${NC}"
echo "$VOLUMES"
echo ""

# Check if container exists and its logs for errors
echo "[3/5] Checking for upgrade-related errors..."
if docker ps -a --format '{{.Names}}' | grep -q "^${CONTAINER_NAME}$"; then
    echo "Container exists. Checking logs for KVStore errors..."

    if docker logs $CONTAINER_NAME 2>&1 | grep -q "KVStore version upgrade precheck FAILED"; then
        echo -e "${RED}✗ DETECTED: KVStore upgrade failure${NC}"
        echo ""
        echo "This usually happens when:"
        echo "  - Upgrading from older Splunk version to 9.4.x"
        echo "  - CPU doesn't support AVX (required for newer MongoDB)"
        echo "  - KVStore database needs migration"
        echo ""
    elif docker logs $CONTAINER_NAME 2>&1 | grep -q "FAILED - RETRYING.*Start Splunk via CLI"; then
        echo -e "${RED}✗ DETECTED: Splunk startup failure${NC}"
        echo ""
    else
        echo -e "${GREEN}✓ No obvious upgrade errors detected${NC}"
        echo ""
        exit 0
    fi
fi

# Provide solutions
echo "[4/5] Available Solutions:"
echo ""
echo "Option 1: Clean Install (RECOMMENDED for testing/learning)"
echo "  - Removes all existing data and configurations"
echo "  - Fresh start with latest Splunk version"
echo "  - Command: sudo ./handle_upgrade.sh --clean"
echo ""
echo "Option 2: Disable KVStore (if you don't need it)"
echo "  - Allows Splunk to start without KVStore"
echo "  - Some features won't work (collections, lookups)"
echo "  - Command: sudo ./handle_upgrade.sh --disable-kvstore"
echo ""
echo "Option 3: Manual Cleanup"
echo "  - Stop container: docker compose down"
echo "  - Remove volumes: docker volume rm splunk_splunk-data splunk_splunk-etc splunk_splunk-var"
echo "  - Restart: sudo docker compose up -d"
echo ""

# Handle command line arguments
if [ "$1" = "--clean" ]; then
    echo "[5/5] Performing clean installation..."
    echo ""

    # ⚠️ WARNING: This permanently deletes:
    #   - All indexed data (logs, events, search results)
    #   - All configurations (inputs, outputs, props.conf, transforms.conf)
    #   - All installed apps and add-ons
    #   - All saved searches, reports, and dashboards
    #   - All user accounts (except admin with default password)
    #   - All lookup tables and KVStore collections
    # You will start with a completely fresh Splunk instance!

    # Stop and remove containers
    echo "Stopping and removing existing containers..."
    docker compose down -v 2>/dev/null || true

    # Remove volumes
    echo "Removing existing volumes..."
    for vol in $VOLUMES; do
        echo "  Removing $vol..."
        docker volume rm $vol 2>/dev/null || true
    done

    echo -e "${GREEN}✓ Cleanup complete!${NC}"
    echo ""
    echo "You can now start fresh with:"
    echo "  sudo docker compose up -d"
    echo ""

elif [ "$1" = "--disable-kvstore" ]; then
    echo "[5/5] Configuring Splunk to disable KVStore..."
    echo ""

    # Stop existing container
    docker compose down 2>/dev/null || true

    # Check which docker-compose file to update
    if [ -f "docker-compose.yml" ]; then
        COMPOSE_FILE="docker-compose.yml"
    else
        echo -e "${RED}ERROR: docker-compose.yml not found${NC}"
        exit 1
    fi

    # Backup original
    cp $COMPOSE_FILE ${COMPOSE_FILE}.backup

    # Check if SPLUNK_DISABLE_KVSTORE is already set
    if grep -q "SPLUNK_DISABLE_KVSTORE" $COMPOSE_FILE; then
        echo "KVStore disable flag already exists in $COMPOSE_FILE"
    else
        # Add environment variable to disable KVStore
        # This is a simple approach - in production you'd want more sophisticated parsing
        echo ""
        echo -e "${YELLOW}Please manually add this line to your docker-compose.yml:${NC}"
        echo ""
        echo "Under the 'environment:' section, add:"
        echo "      - SPLUNK_DISABLE_KVSTORE=true"
        echo ""
        echo "Or edit all compose files with:"
        echo "  ./handle_upgrade.sh --edit-compose"
    fi

    echo -e "${GREEN}✓ Backup created: ${COMPOSE_FILE}.backup${NC}"
    echo ""

elif [ "$1" = "--edit-compose" ]; then
    echo "[5/5] Adding KVStore disable flag to compose files..."

    for compose_file in docker-compose.yml docker-compose.secrets.yml; do
        if [ -f "$compose_file" ]; then
            echo "Processing $compose_file..."

            # Create backup
            cp $compose_file ${compose_file}.backup

            # Check if flag already exists
            if grep -q "SPLUNK_DISABLE_KVSTORE" $compose_file; then
                echo "  ✓ KVStore disable flag already exists"
            else
                # Add SPLUNK_DISABLE_KVSTORE=true after SPLUNK_START_ARGS line
                # Using 'sed' to insert new line while preserving all other settings
                # -i.bak creates backup, /SPLUNK_START_ARGS/a\ means "append after matching line"
                # This is a safe in-place edit that doesn't affect other environment variables
                sed -i.bak '/SPLUNK_START_ARGS/a\
      - SPLUNK_DISABLE_KVSTORE=true' $compose_file
                echo "  ✓ Added SPLUNK_DISABLE_KVSTORE=true"
            fi
        fi
    done

    echo ""
    echo -e "${GREEN}✓ Compose files updated${NC}"
    echo "Backups saved with .backup extension"
    echo ""
    echo "You can now start Splunk with:"
    echo "  sudo docker compose up -d"
    echo ""

else
    echo "[5/5] No action taken."
    echo ""
    echo "Run this script with one of these options:"
    echo "  ./handle_upgrade.sh --clean              # Clean install"
    echo "  ./handle_upgrade.sh --disable-kvstore    # Disable KVStore"
    echo "  ./handle_upgrade.sh --edit-compose       # Auto-edit compose files"
    echo ""
fi

echo "========================================="
echo "For more information, see:"
echo "https://docs.splunk.com/Documentation/Splunk/latest/Admin/MigrateKVstore"
echo "========================================="
