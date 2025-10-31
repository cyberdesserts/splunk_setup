# Secrets Directory

This directory contains sensitive credential files used by `docker-compose.secrets.yml`.

## ⚠️ Security Warning

**NEVER commit actual secrets to git!** All `.txt` files in this directory are automatically ignored by `.gitignore`.

## Setup

Create your secret files:

```bash
# Splunk admin password (must meet complexity requirements)
echo "YourSecurePassword123!" > splunk_password.txt

# HTTP Event Collector token (generate random)
echo "$(openssl rand -hex 32)" > splunk_hec_token.txt

# Secure the files
chmod 600 *.txt
```

## Or Use the Helper Script

```bash
cd ..
./setup_secrets.sh --secrets
```

## Password Requirements

Splunk passwords must have:
- Minimum 8 characters
- At least one uppercase letter
- At least one lowercase letter
- At least one number
- At least one special character

Good examples: `SecurePass123!`, `Splunk2024@Admin`, `Test@Password1`

## Files (Examples)

- `splunk_password.txt.example` - Template for Splunk admin password
- `splunk_hec_token.txt.example` - Template for HEC token

Copy the `.example` files and remove the `.example` extension:

```bash
cp splunk_password.txt.example splunk_password.txt
cp splunk_hec_token.txt.example splunk_hec_token.txt
# Then edit with your actual secrets
```
