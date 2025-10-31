# Splunk Enterprise Docker Setup

Quick start guide for deploying Splunk Enterprise in Docker for security testing and learning. Get a working Splunk instance with syslog collection in under 30 minutes.

**Full tutorial:** [Splunk Enterprise Docker Setup Guide](https://blog.cyberdesserts.com/splunk-enterprise-docker-setup/) on [CyberDesserts](https://blog.cyberdesserts.com)

## Quick Start

```bash
# Clone this repository
git clone https://github.com/cyberdesserts/splunk_setup.git
cd splunk_setup

# RECOMMENDED: Use automated setup script (handles everything)
./setup_and_test.sh

# OR Manual approach:
# 1. (Optional) Set custom password
./setup_secrets.sh --env

# 2. Start Splunk
sudo docker compose up -d

# Access Splunk Web at http://localhost:8000
# Username: admin
# Password: (what you set, or default: Change@123!)
```

## What You Get

- Splunk Enterprise with 60-day trial license
- Web interface on `http://localhost:8000`
- Syslog server (UDP/TCP) on port 514
- Persistent storage across container restarts
- Pre-configured test scripts for validation

## Prerequisites

- [Docker Desktop](https://www.docker.com/products/docker-desktop/) installed and running
- **RAM:** 8GB minimum, **16GB recommended for M1 Macs**
- Administrator/sudo access (for port 514)
- macOS, Linux, or Windows with WSL2

## Password Configuration

The setup supports flexible password configuration:

### Option 1: Automated Setup (Recommended)
```bash
./setup_and_test.sh
```
- Detects existing `.env` file and uses that password
- If no `.env` exists, prompts you to enter password
- Press Enter to use default password: `Change@123!`
- Saves custom passwords to `.env` for reuse

### Option 2: Pre-configure with setup_secrets.sh
The `setup_secrets.sh` helper provides **two password management options**:

**A) .env file (good for local development):**
```bash
./setup_secrets.sh --env
sudo docker compose up -d
```
- Creates `.env` file with strong random password
- Or lets you choose your own custom password
- Simpler setup, suitable for testing and learning

**B) Docker secrets (best for production):**
```bash
./setup_secrets.sh --secrets
sudo docker compose -f docker-compose.secrets.yml up -d
```
- Stores credentials in separate files under `secrets/` directory
- More secure than environment variables
- Recommended for production deployments

### Option 3: Manual .env Creation
```bash
echo "SPLUNK_PASSWORD=YourPassword123!" > .env
echo "SPLUNK_HEC_TOKEN=$(openssl rand -hex 32)" >> .env
sudo docker compose up -d
```

### Password Requirements
- Minimum 8 characters
- At least one uppercase letter
- At least one lowercase letter
- At least one number
- At least one special character

### ⚠️ Security Reminder
**IMPORTANT:** The `.env` file contains sensitive credentials and should **NEVER** be committed to git.

- ✅ This repository includes `.gitignore` to exclude `.env` files automatically
- ✅ The `secrets/` directory is also git-ignored
- ⚠️ Always verify your `.env` file is not tracked: `git status`
- ⚠️ If accidentally committed, rotate credentials immediately and use `git filter-branch` to remove from history

For production deployments, use Docker secrets (Option 2B above) instead of `.env` files for enhanced security.

## Manual Setup

### 1. Start Splunk

```bash
# Requires sudo for privileged port 514
sudo docker compose up -d

# Check startup progress
docker logs -f splunk-enterprise

# Wait for "Ansible playbook complete" message (~2-3 minutes)
```

### 2. Configure Syslog Input

```bash
# Access container shell
docker exec -u splunk -it splunk-enterprise bash

# Configure UDP syslog on port 514
/opt/splunk/bin/splunk add udp 514 \
  -sourcetype syslog \
  -resolvehost true \
  -auth admin:Change@123!

# Verify configuration
/opt/splunk/bin/splunk list udp -auth admin:Change@123!

# Exit container
exit
```

### 3. Send Test Data

```bash
# Use the included test script
./test_syslog.sh

# Or manually send a test message
echo "<134>$(date '+%b %d %H:%M:%S') $(hostname -s) test: Hello Splunk" | nc -u -w 1 localhost 514
```

### 4. Search in Splunk

1. Open http://localhost:8000
2. Login with `admin` / `Change@123!`
3. Go to **Search & Reporting**
4. Run search query:

```spl
index=main sourcetype=syslog
| table _time host program message
```

## Project Structure

```
.
├── docker-compose.yml              # Main config (supports .env file with fallback defaults)
├── docker-compose.m1-override.yml  # M1 Mac optimization (higher resource limits)
├── docker-compose.secrets.yml      # Production config using Docker secrets (advanced)
├── .env.example                    # Template for .env file
├── .gitignore                      # Excludes secrets from git
├── setup_secrets.sh                # Helper script to generate secure credentials
├── setup_and_test.sh               # Automated setup with M1 detection and container reuse
├── handle_upgrade.sh               # Upgrade issue handler and diagnostic tool
├── test_syslog.sh                  # Send sample syslog test data
├── secrets/                        # Directory for Docker secrets (git-ignored)
│   ├── README.md                   # Secrets documentation
│   ├── splunk_password.txt.example
│   └── splunk_hec_token.txt.example
└── README.md                       # This file
```

## Useful Commands

```bash
# View logs
docker logs splunk-enterprise

# Stop Splunk (data persists)
docker compose down

# Stop and remove all data
docker compose down -v

# Restart Splunk
docker compose restart

# Access container shell
docker exec -u splunk -it splunk-enterprise bash
```

## Testing Scripts

### Automated Setup (`setup_and_test.sh`)

Handles the complete workflow:
- Starts Splunk container
- Waits for ready state
- Configures syslog input
- Sends test data
- Verifies ingestion

```bash
sudo ./setup_and_test.sh
```

### Manual Testing (`test_syslog.sh`)

Sends 10 sample security-related syslog messages:
- Authentication events
- Firewall blocks
- Web server access
- Network IDS alerts
- VPN connections

```bash
./test_syslog.sh
```

## Troubleshooting

### Port 514 Permission Issues

If you can't use port 514, modify `docker-compose.yml`:

```yaml
ports:
  - "1514:514/udp"  # Use port 1514 externally
  - "1514:514/tcp"
```

Then send test data to port 1514 instead:

```bash
echo "<134>$(date '+%b %d %H:%M:%S') $(hostname -s) test: message" | nc -u localhost 1514
```

### Container Won't Start

```bash
# Check if port is already in use
sudo lsof -i :514

# View detailed logs
docker logs splunk-enterprise

# Remove and recreate
docker compose down -v
sudo docker compose up -d
```

### License Not Accepted Error

If you see repeated "License not accepted" errors in the logs:

**Symptoms:**
```
License not accepted, please adjust SPLUNK_GENERAL_TERMS and/or SPLUNK_START_ARGS
```

**Solution:**

This is a newer requirement from Splunk. All docker-compose files in this repository have been updated to include the required environment variables. If you customized your compose file, ensure you have **both** of these lines:

```yaml
environment:
  - SPLUNK_START_ARGS=--accept-license
  - SPLUNK_GENERAL_TERMS=--accept-sgt-current-at-splunk-com
```

**After updating:**
```bash
docker compose down
sudo docker compose up -d
```

**Note:** By using these flags, you are accepting the [Splunk General Terms](https://www.splunk.com/en_us/legal/splunk-general-terms.html).

### No Data Appearing

```bash
# Verify UDP input is configured
docker exec -u splunk splunk-enterprise \
  /opt/splunk/bin/splunk list udp -auth admin:Change@123!

# Test network connectivity
sudo tcpdump -i lo -n port 514
# Then send test data in another terminal

# Check for indexing delays (wait 30-60 seconds)
```

### KVStore Upgrade Failures

If you encounter KVStore upgrade errors when starting Splunk (common when upgrading from older versions):

**Symptoms:**
- Error: "KVStore version upgrade precheck FAILED"
- Error: "isSupportedArchitecture=0"
- Splunk fails to start after upgrade
- Ansible playbook fails during startup

**Cause:**
- Existing Splunk data from an older version
- CPU doesn't support AVX (required for newer MongoDB/KVStore)
- KVStore database needs migration to version 4.2+

**Solutions:**

**Option 1: Clean Install (Recommended for Testing/Learning)**
```bash
# Use the automated upgrade handler
./handle_upgrade.sh --clean

# Or manually
docker compose down -v
sudo docker compose up -d
```

**Option 2: Disable KVStore** (if you don't need collections/lookups)
```bash
# Automatic method
./handle_upgrade.sh --edit-compose
sudo docker compose up -d

# Manual method - add to docker-compose.yml under environment:
# - SPLUNK_DISABLE_KVSTORE=true
```

**Option 3: Use Upgrade Handler**
```bash
# Run the diagnostic tool
./handle_upgrade.sh

# Follow the interactive prompts to:
# - Detect upgrade issues
# - Clean volumes
# - Disable KVStore
# - Get detailed error information
```

**Prevention:**
The `setup_and_test.sh` script now automatically detects existing volumes and warns you before proceeding with potential upgrades.

For more information:
- [Splunk KVStore Migration Docs](https://docs.splunk.com/Documentation/Splunk/latest/Admin/MigrateKVstore)
- [KVStore Upgrade Guide](https://docs.splunk.com/Documentation/Splunk/9.3.0/Admin/MigrateKVstore#Upgrade_KV_store_server_to_version_4.2)

### M1 Mac Performance and High CPU Usage

If you're running on Apple Silicon (M1/M2/M3), you may experience high CPU usage and slower startup times.

**Why This Happens:**
- Splunk Docker images are built for x86/AMD64 architecture
- Your M1 Mac runs ARM64 architecture
- Docker uses Rosetta 2 emulation to run x86 containers on ARM
- Emulation is CPU-intensive, especially during startup

**Expected Behavior:**
- **Startup time:** 5-10 minutes (vs. 2-3 minutes on Intel Macs)
- **Initial CPU usage:** 200-2000% during startup (this is normal!)
- **CPU settles down:** After startup completes, CPU usage drops to normal levels
- **Resource limits:** Docker-compose now includes CPU/memory limits to prevent system slowdown

**What We've Done:**
The `docker-compose.yml` file includes resource limits:
```yaml
deploy:
  resources:
    limits:
      cpus: '2.0'      # Max 2 CPU cores
      memory: 4G       # Max 4GB RAM
```

**Optimization Guide for M1 Users:**

### Step 1: Enable Docker Desktop Rosetta 2 (10-20% improvement)

Rosetta 2 provides optimized x86 emulation on Apple Silicon.

1. Open **Docker Desktop**
2. Click the gear icon (⚙️) → **Settings**
3. Navigate to **Features in development**
4. Enable **"Use Rosetta for x86/amd64 emulation on Apple Silicon"**
5. Click **Apply & Restart**

**Verification:** After restart, emulation should be noticeably faster.

### Step 2: Increase Docker Resource Allocation (20-30% improvement)

Give Docker more resources to handle emulation overhead.

1. Open **Docker Desktop** → **Settings**
2. Navigate to **Resources**
3. Adjust the sliders:
   - **CPUs:** Set to **4-6 cores** (default is usually 2)
   - **Memory:** Set to **8-12GB** (default is usually 2-4GB)
   - **Swap:** 1-2GB (optional)
4. Click **Apply & Restart**

**Note:** These settings depend on your total system RAM. With 8GB total, use 6GB for Docker. With 16GB+, use 8-12GB.

### Step 3: Use Container Reuse (80% faster restarts)

Instead of creating fresh containers each time:

```bash
# First run (slow - creates everything)
./setup_and_test.sh
# ... wait 5-10 minutes ...

# Subsequent runs (fast - reuses container)
./setup_and_test.sh
# Choose [S] Start existing
# ... starts in seconds! ...
```

### Step 4: Monitor Performance

Watch resource usage in real-time:

```bash
# Monitor container resources
docker stats splunk-enterprise

# Stop monitoring: Ctrl+C
```

### Additional Tips

1. **Close other apps** during initial Splunk startup
2. **System Requirements:** 16GB total RAM recommended (8GB minimum)
3. **Be patient:** Wait for "Ansible playbook complete" message
4. **First startup is slowest:** Subsequent restarts are much faster

### Performance Expectations

| Action | Intel Mac | M1 Mac (Default) | M1 Mac (Optimized) |
|--------|-----------|------------------|---------------------|
| First startup | 2-3 min | 8-12 min | 5-8 min |
| Container restart | 30 sec | 2-3 min | 1-2 min |
| Steady-state CPU | 5-15% | 10-25% | 8-20% |

### If It's Still Too Slow

- ✅ **Use existing containers:** `./setup_and_test.sh` → [S]tart existing
- ✅ **Reduce data volume:** Less indexed data = faster startup
- ✅ **Use Intel cloud VM:** AWS EC2, DigitalOcean (native x86 performance)
- ✅ **Wait for ARM support:** Check Splunk roadmap (no ETA currently)

### Alternative: Higher Resource Override

For M1 users who want even more resources allocated to Splunk:

```bash
# Use the M1-optimized compose override
docker compose -f docker-compose.yml -f docker-compose.m1-override.yml up -d
```

See `docker-compose.m1-override.yml` for details.

## Data Persistence

Splunk data persists across container restarts using Docker volumes:

- `splunk-data` - Indexed data, logs, lookups
- `splunk-etc` - Configuration files, apps, settings

```bash
# List volumes
docker volume ls | grep splunk

# Inspect a volume
docker volume inspect splunk_setup_splunk-data
```

## Next Steps

- **Add more data sources:** Windows Event Logs, cloud services (AWS, Azure), network devices
- **Create alerts:** Failed authentication, suspicious activity detection
- **Build dashboards:** Security monitoring, compliance reporting
- **Install apps:** [Splunk Security Essentials](https://splunkbase.splunk.com/app/3435/), [Splunk Add-on for Unix/Linux](https://splunkbase.splunk.com/app/833/)
- **Learn SPL:** [Splunk Fundamentals 1](https://www.splunk.com/en_us/training.html) (free training)

## License Information

- **Trial License (60 days):** Full enterprise features, unlimited ingestion
- **After 60 days (Splunk Free):** 500MB/day limit, single user, no alerting

Request a [developer license](https://dev.splunk.com/) for extended testing.

## Resources

- **Full Tutorial:** [Splunk Enterprise Docker Setup](https://blog.cyberdesserts.com/splunk-enterprise-docker-setup/)
- **Splunk Docs:** https://docs.splunk.com/
- **Docker Image:** https://github.com/splunk/docker-splunk
- **Community:** https://community.splunk.com/
- **Blog:** [CyberDesserts](https://blog.cyberdesserts.com)

## Related Tutorials

- [ELK Stack Security Monitoring Tutorial](https://blog.cyberdesserts.com/elk-stack-security-monitoring-tutorial/)

## Contributing

Found an issue or have improvements? Open an issue or pull request!

## Author

**CyberDesserts**
Security-focused tutorials and guides

- Blog: https://blog.cyberdesserts.com
- GitHub: https://github.com/cyberdesserts

---

**Last Updated:** October 2025
