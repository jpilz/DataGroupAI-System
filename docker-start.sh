#!/bin/bash

# Docker AI Environment - Quick Start Script
# This script helps you get started with the local AI development environment

set -e

echo "=========================================="
echo "Docker AI Environment - Quick Start"
echo "=========================================="
echo ""

# Colors for output
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m' # No Color

# Check if Docker is running
if ! docker info > /dev/null 2>&1; then
    echo -e "${RED}Error: Docker is not running. Please start Docker Desktop first.${NC}"
    exit 1
fi

echo -e "${GREEN}✓${NC} Docker is running"

# Check if .env.local exists
if [ ! -f .env.local ]; then
    echo -e "${YELLOW}⚠${NC}  .env.local not found. Creating from template..."
    cp .env.local.example .env.local
    echo -e "${YELLOW}⚠${NC}  Please edit .env.local and update the passwords/secrets"
    echo ""
    echo "Required changes:"
    echo "  - POSTGRES_PASSWORD"
    echo "  - JWT_SECRET (generate with: openssl rand -base64 32)"
    echo "  - WEBUI_SECRET_KEY (generate with: openssl rand -base64 32)"
    echo ""
    read -p "Press Enter after updating .env.local to continue..."
else
    echo -e "${GREEN}✓${NC} .env.local exists"
fi

# Check if docker-compose.yml exists
if [ ! -f docker-compose.yml ]; then
    echo -e "${RED}Error: docker-compose.yml not found${NC}"
    exit 1
fi

echo -e "${GREEN}✓${NC} docker-compose.yml exists"

# Create directories if they don't exist
mkdir -p docker/documents docker/n8n/workflows docker/supabase

echo ""
echo "Starting services..."
echo ""

# Start services
docker-compose up -d

# Wait a bit for services to initialize
echo ""
echo "Waiting for services to initialize..."
sleep 10

# Check service status
echo ""
echo "Service Status:"
docker-compose ps

echo ""
echo "=========================================="
echo "Next Steps:"
echo "=========================================="
echo ""
echo "1. Pull LLM models:"
echo -e "   ${YELLOW}docker exec -it ollama ollama pull nomic-embed-text${NC}"
echo -e "   ${YELLOW}docker exec -it ollama ollama pull llama3.2${NC}"
echo ""
echo "2. Access services:"
echo -e "   Open WebUI:      ${GREEN}http://localhost:3030${NC}"
echo -e "   Supabase Studio: ${GREEN}http://localhost:54323${NC}"
echo -e "   n8n:             ${GREEN}http://localhost:5678${NC}"
echo ""
echo "3. View logs:"
echo -e "   ${YELLOW}docker-compose logs -f${NC}"
echo ""
echo "4. Read full documentation:"
echo -e "   ${YELLOW}cat DOCKER_SETUP.md${NC}"
echo ""
echo "=========================================="
echo ""
