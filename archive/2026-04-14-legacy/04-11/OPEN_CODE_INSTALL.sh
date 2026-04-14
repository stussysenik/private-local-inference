#!/bin/bash
# 🚀 SOVEREIGN SWARM: ONE-CLICK INSTALLER (A100 80GB)
# Port: 11435 (Protected) | Model: Gemma 4 (31B)

echo "[1/5] Updating System & Installing Dependencies..."
sudo apt update && sudo apt install -y nginx curl git htop

echo "[2/5] Installing Ollama..."
curl -fsSL https://ollama.com/install.sh | sh

echo "[3/5] Configuring Protected Nginx Proxy (Port 11435)..."
cat <<EOF | sudo tee /etc/nginx/sites-available/ollama
server {
    listen 11435;
    location / {
        if (\$http_authorization != "Bearer founder-mode-unlocked") {
            return 401 "Unauthorized: Invalid API Key\n";
        }
        proxy_pass http://127.0.0.1:11434;
        proxy_set_header Host \$host;
        proxy_buffering off;
        proxy_read_timeout 3600s;
    }
}
EOF
sudo ln -sf /etc/nginx/sites-available/ollama /etc/nginx/sites-enabled/
sudo rm -f /etc/nginx/sites-enabled/default
sudo nginx -t && sudo service nginx restart

echo "[4/5] Registering Gemma 4 (31B)..."
# Assuming the GGUF exists in the standard path
MOD_PATH="/home/ubuntu/models/gemma-4-31B-it-GGUF/gemma-4-31B-it-UD-Q2_K_XL.gguf"
if [ -f "$MOD_PATH" ]; then
    echo "FROM $MOD_PATH" > Modelfile.gemma
    ollama create gemma-4 -f Modelfile.gemma
    echo "Pre-loading model..."
    curl -s -X POST http://localhost:11434/api/generate -d '{"model": "gemma-4", "keep_alive": "24h"}' > /dev/null &
else
    echo "[WARN] GGUF not found at $MOD_PATH. Please download it manually."
fi

echo "[5/5] Setup Complete!"
echo "API URL: http://$(curl -s ifconfig.me):11435/v1"
echo "API Key: founder-mode-unlocked"
