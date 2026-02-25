#!/bin/bash
#
# Function to display error and exit
error_exit() {
    echo "Error: $1" >&2
    exit 1
}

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

echo "Creating n8n directory..."
mkdir -p ~/.n8n || error_exit "Failed to create n8n directory."
cd ~/.n8n || error_exit "Failed to change to n8n directory."

echo "Creating docker-compose.yml for n8n in $(pwd)..."
cat <<EOL > docker-compose.yml
# version: '3.8'

services:
  n8n:
    image: n8nio/n8n
    restart: always
    ports:
      - "5678:5678" # The first port is the host port, the second is the container port.
    environment:
      # Set the timezone for the n8n container to match the host
      - GENERIC_TIMEZONE="America/Detroit"
      - TZ="America/Detroit"
      - N8N_RUNNERS_ENABLED=true
      - N8N_ENFORCE_SETTINGS_FILE_PERMISSIONS=true
      - N8N_SECURE_COOKIE=false
    volumes: # Persist data
      - ./n8n_data:/home/administrator/n8n/.n8n

volumes:
  n8n_data:
EOL

echo "Starting n8n with Docker Compose..."
docker compose up -d || error_exit "Failed to start n8n."

echo "n8n has been started successfully!"
echo "You can access it by navigating to http://$(hostname -I | awk '{print $1}'):5678 or http://localhost:5678 in your browser."






