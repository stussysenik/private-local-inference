#!/bin/bash
# MTS Swarm Systemd Service Installer
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SERVICE_NAME="mts-swarm"
SERVICE_FILE="$SCRIPT_DIR/mts-swarm.service"
SYSTEMD_DIR="/etc/systemd/system"

echo "═══════════════════════════════════════════════════════════"
echo "  🔥 MTS SWARM SYSTEMD SERVICE INSTALLER"
echo "═══════════════════════════════════════════════════════════"
echo ""

# Check if running as root for system-wide install
if [ "$EUID" -ne 0 ]; then 
    echo "⚠️  This script needs sudo to install the systemd service."
    echo "   Running: sudo $0"
    sudo "$0" "$@"
    exit 0
fi

# Verify service file exists
if [ ! -f "$SERVICE_FILE" ]; then
    echo "❌ ERROR: Service file not found at $SERVICE_FILE"
    exit 1
fi

# Create log file with proper permissions
touch /var/log/mts-swarm.log
chown ubuntu:ubuntu /var/log/mts-swarm.log
chmod 644 /var/log/mts-swarm.log

# Stop existing service if running
if systemctl is-active --quiet "$SERVICE_NAME"; then
    echo "🛑 Stopping existing $SERVICE_NAME service..."
    systemctl stop "$SERVICE_NAME"
fi

# Install service file
echo "📋 Installing systemd service..."
cp "$SERVICE_FILE" "$SYSTEMD_DIR/"
chmod 644 "$SYSTEMD_DIR/mts-swarm.service"

# Reload systemd
systemctl daemon-reload

echo ""
echo "═══════════════════════════════════════════════════════════"
echo "  ✅ SERVICE INSTALLED SUCCESSFULLY"
echo "═══════════════════════════════════════════════════════════"
echo ""
echo "Available commands:"
echo ""
echo "  Start the service:"
echo "    sudo systemctl start $SERVICE_NAME"
echo ""
echo "  Enable auto-start on boot:"
echo "    sudo systemctl enable $SERVICE_NAME"
echo ""
echo "  Check status:"
echo "    sudo systemctl status $SERVICE_NAME"
echo ""
echo "  View logs:"
echo "    sudo journalctl -u $SERVICE_NAME -f"
echo "    tail -f /var/log/mts-swarm.log"
echo ""
echo "  Stop the service:"
echo "    sudo systemctl stop $SERVICE_NAME"
echo ""
echo "═══════════════════════════════════════════════════════════"
echo ""

# Ask if user wants to start now
read -p "🚀 Start the service now? [Y/n]: " -n 1 -r
echo
if [[ ! $REPLY =~ ^[Nn]$ ]]; then
    echo "Starting $SERVICE_NAME..."
    systemctl start "$SERVICE_NAME"
    sleep 2
    
    if systemctl is-active --quiet "$SERVICE_NAME"; then
        echo "✅ Service is running!"
        echo ""
        echo "Check status with: sudo systemctl status $SERVICE_NAME"
        echo "View logs with:   sudo journalctl -u $SERVICE_NAME -f"
    else
        echo "❌ Service failed to start. Check logs:"
        echo "   sudo journalctl -u $SERVICE_NAME -n 50"
    fi
fi
