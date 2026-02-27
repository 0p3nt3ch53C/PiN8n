#!/bin/bash
#
# Function to display error and exit
error_exit() {
    echo "Error: $1" >&2
    exit 1
}

# Update swap to use more memory
sudo dphys-swapfile swapoff
sudo sed -i 's/CONF_SWAPSIZE=512/CONF_SWAPSIZE=20480/g' /etc/dphys-swapfile
sudo sed -i 's/#CONF_MAXSWAP=2048/CONF_MAXSWAP=20480/g' /etc/dphys-swapfile
# CONF_SWAPSIZE=512 -> CONF_SWAPSIZE=20480

free -h

# Stop the swap service gracefully
sudo systemctl stop dphys-swapfile

# Reconfigure swap settings
sudo /etc/init.d/dphys-swapfile setup

# Start the swap service
sudo systemctl start dphys-swapfile

# Enable swap service to start at boot
sudo systemctl enable dphys-swapfile

sudo systemctl start dphys-swapfile

free -h

mkdir containers && cd containers

# Check if Docker is installed
if ! command -v docker &> /dev/null; then
    echo "Docker is not installed. Installing Docker..."
    curl -fsSL https://get.docker.com -o get-docker.sh || error_exit "Failed to download Docker installation script."
    sudo sh get-docker.sh || error_exit "Failed to install Docker."
    sudo usermod -aG docker $USER || error_exit "Failed to add user to docker group."
    echo "Docker installed successfully. Please log out and log back in for group changes to take effect, then re-run this script to continue."
    exit 0
fi

# Check if user is in docker group. If not, they need to log out and back in.
if ! command -v docker-compose &> /dev/null; then
    echo "Docker Compose is not installed. Installing Docker Compose..."
    # Determine the latest Docker Compose version
    COMPOSE_VERSION=$(curl -s https://api.github.com/repos/docker/compose/releases/latest | grep tag_name | cut -d : -f 2,3 | tr -d \"\, | awk '{print $1}')
    sudo curl -L "https://github.com/docker/compose/releases/download/${COMPOSE_VERSION}/docker-compose-$(uname -s)-$(uname -m)" -o /usr/local/bin/docker-compose || error_exit "Failed to download Docker Compose."
    sudo chmod +x /usr/local/bin/docker-compose || error_exit "Failed to set execute permissions for Docker Compose."
    echo "Docker Compose installed successfully."
fi

if ! groups $USER | grep -q '\bdocker\b'; then
    echo "You have been added to the 'docker' group. Please log out and log back in, then re-run this script."
    exit 0
fi

# Check if Docker Compose (v2 plugin) is installed
if ! docker compose version &> /dev/null; then
    echo "Docker Compose plugin is not installed. Installing..."
    sudo apt-get update || error_exit "Failed to update package lists."
    sudo apt-get install -y docker-compose-plugin || error_exit "Failed to install docker-compose-plugin."
    echo "Docker Compose plugin installed successfully."
fi

sudo bash -c 'echo "net.ipv4.ip_unprivileged_port_start=443" > /etc/sysctl.conf'

sudo sysctl -p

DOMAIN_NAME="pisecone.local"

cat <<EOL > docker-compose.yml
services:
  # 1. Caddy Reverse Proxy
  caddy:
    image: caddy:latest
    container_name: caddy
    restart: unless-stopped
    ports:
      - "443:443"
    command: caddy reverse-proxy --from ${DOMAIN_NAME} --to http://n8n:5678
    volumes:
      - ./caddy/data:/data
      - ./caddy/config:/config
    networks:
      - rpi_network

  # 2. Ollama LLM Server
  ollama:
    image: ollama/ollama:latest
    container_name: ollama
    restart: unless-stopped
    ports:
      - "11434:11434"
    volumes:
      - ./ollama:/root/.ollama
    networks:
      - rpi_network
    # Modern Compose lifecycle hook natively pulls the model after the server starts
    post_start:
      - command: |
          sh -c "sleep 5 && ollama pull llama3.2 && echo 'Model pulled successfully'"

  # 3. Secure n8n Instance
  n8n:
    image: n8nio/n8n:latest
    container_name: n8n
    restart: unless-stopped
    environment:
      - N8N_HOST=${DOMAIN_NAME}
      - N8N_PORT=5678
      - N8N_PROTOCOL=https
      - NODE_ENV=production
      - WEBHOOK_URL=https://${DOMAIN_NAME}/
    volumes:
      - ./n8n:/home/user/.n8n
    networks:
      - rpi_network

networks:
  rpi_network:
    driver: bridge
EOL


docker compose down -v
echo "Starting n8n with Docker Compose..."
docker compose up --build --force-recreate --detach

echo "n8n has been started successfully!"
echo "You can access it by navigating to http://$DOMAIN_NAME in your browser."
