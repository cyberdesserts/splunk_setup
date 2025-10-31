#!/bin/bash

# Splunk Secrets Setup Helper
# Helps create secure credential files for Docker Compose

set -e

BOLD='\033[1m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m' # No Color

echo ""
echo "========================================="
echo "  Splunk Secrets Setup Helper"
echo "========================================="
echo ""

# Function to validate password complexity
validate_password() {
    local password=$1
    local length=${#password}

    if [ $length -lt 8 ]; then
        echo -e "${RED}❌ Password must be at least 8 characters${NC}"
        return 1
    fi

    if ! [[ "$password" =~ [A-Z] ]]; then
        echo -e "${RED}❌ Password must contain at least one uppercase letter${NC}"
        return 1
    fi

    if ! [[ "$password" =~ [a-z] ]]; then
        echo -e "${RED}❌ Password must contain at least one lowercase letter${NC}"
        return 1
    fi

    if ! [[ "$password" =~ [0-9] ]]; then
        echo -e "${RED}❌ Password must contain at least one number${NC}"
        return 1
    fi

    if ! [[ "$password" =~ [^a-zA-Z0-9] ]]; then
        echo -e "${RED}❌ Password must contain at least one special character${NC}"
        return 1
    fi

    return 0
}

# Function to generate random password
generate_password() {
    # Generate a random password that meets Splunk requirements
    local length=${1:-16}
    local password=""

    # Ensure at least one of each required character type
    password+=$(LC_ALL=C tr -dc 'A-Z' < /dev/urandom | head -c 2)
    password+=$(LC_ALL=C tr -dc 'a-z' < /dev/urandom | head -c 2)
    password+=$(LC_ALL=C tr -dc '0-9' < /dev/urandom | head -c 2)
    password+=$(LC_ALL=C tr -dc '!@#$%^&*' < /dev/urandom | head -c 2)

    # Fill the rest with random characters
    local remaining=$((length - 8))
    password+=$(LC_ALL=C tr -dc 'A-Za-z0-9!@#$%^&*' < /dev/urandom | head -c $remaining)

    # Shuffle the password
    echo "$password" | fold -w1 | shuf | tr -d '\n'
}

# Function to generate HEC token
generate_hec_token() {
    openssl rand -hex 32
}

# Determine which method to use
METHOD=""
if [ "$1" == "--secrets" ] || [ "$1" == "-s" ]; then
    METHOD="secrets"
elif [ "$1" == "--env" ] || [ "$1" == "-e" ]; then
    METHOD="env"
elif [ "$1" == "--help" ] || [ "$1" == "-h" ]; then
    echo "Usage: $0 [--env|--secrets|--help]"
    echo ""
    echo "Options:"
    echo "  --env, -e      Create .env file (recommended for most users)"
    echo "  --secrets, -s  Create secrets files (recommended for production)"
    echo "  --help, -h     Show this help message"
    echo ""
    echo "If no option is provided, you'll be prompted to choose."
    exit 0
fi

# If no method specified, ask user
if [ -z "$METHOD" ]; then
    echo "Which configuration method would you like to use?"
    echo ""
    echo "  1) .env file (recommended for most users)"
    echo "  2) Docker secrets (production-grade security)"
    echo ""
    read -p "Enter choice [1-2]: " choice

    case $choice in
        1) METHOD="env" ;;
        2) METHOD="secrets" ;;
        *) echo -e "${RED}Invalid choice${NC}"; exit 1 ;;
    esac
fi

echo ""
echo -e "${BOLD}Selected method: $METHOD${NC}"
echo ""

# Setup based on method
if [ "$METHOD" == "env" ]; then
    echo "Creating .env file..."
    echo ""

    # Check if .env already exists
    if [ -f ".env" ]; then
        read -p ".env file already exists. Overwrite? [y/N]: " overwrite
        if [ "$overwrite" != "y" ] && [ "$overwrite" != "Y" ]; then
            echo "Aborted."
            exit 0
        fi
    fi

    # Ask for password or generate
    echo "Splunk admin password setup:"
    echo "  1) Enter custom password"
    echo "  2) Generate random secure password"
    echo ""
    read -p "Enter choice [1-2]: " pwd_choice

    if [ "$pwd_choice" == "1" ]; then
        while true; do
            read -sp "Enter Splunk password: " SPLUNK_PASSWORD
            echo ""
            if validate_password "$SPLUNK_PASSWORD"; then
                echo -e "${GREEN}✓ Password accepted${NC}"
                break
            fi
            echo "Please try again with a password that meets all requirements."
        done
    else
        SPLUNK_PASSWORD=$(generate_password 16)
        echo -e "${GREEN}✓ Generated secure password${NC}"
    fi

    # Generate HEC token
    echo ""
    read -p "Generate random HEC token? [Y/n]: " gen_token
    if [ "$gen_token" == "n" ] || [ "$gen_token" == "N" ]; then
        read -p "Enter HEC token: " SPLUNK_HEC_TOKEN
    else
        SPLUNK_HEC_TOKEN=$(generate_hec_token)
        echo -e "${GREEN}✓ Generated HEC token${NC}"
    fi

    # Create .env file
    cat > .env << EOF
# Splunk Environment Variables
# Generated: $(date)
# ⚠️  KEEP THIS FILE SECURE - Never commit to git!

# Splunk admin password
SPLUNK_PASSWORD=${SPLUNK_PASSWORD}

# HTTP Event Collector (HEC) token
SPLUNK_HEC_TOKEN=${SPLUNK_HEC_TOKEN}
EOF

    chmod 600 .env

    echo ""
    echo -e "${GREEN}=========================================${NC}"
    echo -e "${GREEN}✓ .env file created successfully!${NC}"
    echo -e "${GREEN}=========================================${NC}"
    echo ""
    echo "Your credentials:"
    echo "  Password: $SPLUNK_PASSWORD"
    echo "  HEC Token: $SPLUNK_HEC_TOKEN"
    echo ""
    echo -e "${YELLOW}⚠️  Save these credentials securely!${NC}"
    echo ""
    echo "To start Splunk:"
    echo "  sudo docker compose up -d"
    echo ""
    echo "Or use the automated setup script:"
    echo "  ./setup_and_test.sh"
    echo ""

elif [ "$METHOD" == "secrets" ]; then
    echo "Creating secrets files..."
    echo ""

    # Create secrets directory if it doesn't exist
    mkdir -p secrets

    # Check if files already exist
    if [ -f "secrets/splunk_password.txt" ] || [ -f "secrets/splunk_hec_token.txt" ]; then
        read -p "Secret files already exist. Overwrite? [y/N]: " overwrite
        if [ "$overwrite" != "y" ] && [ "$overwrite" != "Y" ]; then
            echo "Aborted."
            exit 0
        fi
    fi

    # Ask for password or generate
    echo "Splunk admin password setup:"
    echo "  1) Enter custom password"
    echo "  2) Generate random secure password"
    echo ""
    read -p "Enter choice [1-2]: " pwd_choice

    if [ "$pwd_choice" == "1" ]; then
        while true; do
            read -sp "Enter Splunk password: " SPLUNK_PASSWORD
            echo ""
            if validate_password "$SPLUNK_PASSWORD"; then
                echo -e "${GREEN}✓ Password accepted${NC}"
                break
            fi
            echo "Please try again with a password that meets all requirements."
        done
    else
        SPLUNK_PASSWORD=$(generate_password 16)
        echo -e "${GREEN}✓ Generated secure password${NC}"
    fi

    # Generate HEC token
    echo ""
    read -p "Generate random HEC token? [Y/n]: " gen_token
    if [ "$gen_token" == "n" ] || [ "$gen_token" == "N" ]; then
        read -p "Enter HEC token: " SPLUNK_HEC_TOKEN
    else
        SPLUNK_HEC_TOKEN=$(generate_hec_token)
        echo -e "${GREEN}✓ Generated HEC token${NC}"
    fi

    # Create secret files
    echo "$SPLUNK_PASSWORD" > secrets/splunk_password.txt
    echo "$SPLUNK_HEC_TOKEN" > secrets/splunk_hec_token.txt

    chmod 600 secrets/*.txt

    echo ""
    echo -e "${GREEN}=========================================${NC}"
    echo -e "${GREEN}✓ Secret files created successfully!${NC}"
    echo -e "${GREEN}=========================================${NC}"
    echo ""
    echo "Your credentials:"
    echo "  Password: $SPLUNK_PASSWORD"
    echo "  HEC Token: $SPLUNK_HEC_TOKEN"
    echo ""
    echo -e "${YELLOW}⚠️  Save these credentials securely!${NC}"
    echo ""
    echo "Files created:"
    echo "  secrets/splunk_password.txt"
    echo "  secrets/splunk_hec_token.txt"
    echo ""
    echo "To start Splunk:"
    echo "  sudo docker compose -f docker-compose.secrets.yml up -d"
    echo ""
fi

echo "Next steps:"
echo "  1. Start Splunk with the command above"
echo "  2. Access web UI at http://localhost:8000"
echo "  3. Login with username 'admin' and your password"
echo ""
