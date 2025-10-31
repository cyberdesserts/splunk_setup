#!/bin/bash

# Splunk Syslog Test Script
# Sends sample security-related syslog messages to test Splunk ingestion

HOST="localhost"
PORT="514"
HOSTNAME=$(hostname -s)

function send_syslog() {
    local program=$1
    local message=$2
    timestamp=$(date '+%b %d %H:%M:%S')

    # RFC 3164 Syslog Format: <priority>timestamp hostname program: message
    #
    # Priority Value Calculation (per RFC 3164):
    #   Priority = (Facility * 8) + Severity
    #   Example: 134 = (16 * 8) + 6 = local0 facility + info severity
    #
    # Common Facilities:
    #   0 = kernel, 1 = user, 4 = auth, 16-23 = local0-local7 (custom apps)
    #
    # Severity Levels (0-7):
    #   0 = Emergency, 1 = Alert, 2 = Critical, 3 = Error
    #   4 = Warning, 5 = Notice, 6 = Informational, 7 = Debug
    #
    # Why 134 (local0.info)?
    #   - local0 (facility 16) commonly used for custom security tools
    #   - info (severity 6) appropriate for test/demo data
    #   - Not critical enough to trigger alerts, but visible in logs
    syslog_msg="<134>$timestamp $HOSTNAME $program: $message"

    echo "$syslog_msg" | nc -u -w 1 $HOST $PORT
    echo "Sent: $program - $message"
}

echo "========================================="
echo "Splunk Syslog Ingestion Test"
echo "========================================="
echo "Target: $HOST:$PORT"
echo "Sending 10 security test messages..."
echo ""

send_syslog "security-test" "Authentication successful - User admin login from 192.168.1.100"
sleep 1

send_syslog "firewall-test" "Blocked connection attempt to port 22 from 10.0.0.50"
sleep 1

send_syslog "web-server" "HTTP GET /admin from suspicious IP 203.0.113.42"
sleep 1

send_syslog "system-monitor" "CPU usage spike detected: 95% utilization on web-server-01"
sleep 1

send_syslog "alert-test" "Security alert: Multiple failed login attempts detected for user root"
sleep 1

send_syslog "network-ids" "Potential port scan detected from 192.168.100.50 targeting 172.16.0.10"
sleep 1

send_syslog "vpn-gateway" "VPN connection established: user jdoe from 203.0.113.100"
sleep 1

send_syslog "dns-server" "DNS query for suspicious domain: malicious-site.example.com from 10.10.10.25"
sleep 1

send_syslog "file-integrity" "File modification detected: /etc/passwd modified by root"
sleep 1

send_syslog "proxy-server" "HTTPS connection blocked to category: malware from 192.168.50.75"

echo ""
echo "========================================="
echo "Test complete!"
echo "========================================="
echo ""
echo "To verify in Splunk:"
echo "1. Open http://localhost:8000"
echo "2. Go to Search & Reporting"
echo "3. Run: index=main sourcetype=syslog"
echo "4. Set time range to 'Last 60 minutes'"
echo ""
