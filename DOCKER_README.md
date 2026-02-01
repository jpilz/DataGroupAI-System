# Docker AI Environment - Quick Reference

This folder contains a complete Docker Compose setup for local AI development with LLM capabilities, document ingestion, and RAG (Retrieval Augmented Generation).

## What's Included

### Services
- **Ollama** - Local LLM runtime (optimized for Apple Silicon M4 Pro)
- **Open WebUI** - ChatGPT-like interface with RAG support
- **Supabase** - Full self-hosted stack with PostgreSQL + pgvector
- **n8n** - Workflow automation for document processing

### File Structure

```
.
├── docker-compose.yml              # Main orchestration file
├── .env.local                      # Your local configuration (DO NOT COMMIT)
├── .env.local.example             # Template for .env.local
├── docker-start.sh                # Quick start script
├── DOCKER_SETUP.md                # Complete setup guide
│
└── docker/
    ├── documents/                 # Drop documents here for auto-ingestion
    │   └── README.md             # Document ingestion guide
    ├── n8n/
    │   └── workflows/
    │       └── document-ingestion-workflow.json
    └── supabase/
        ├── init.sql              # pgvector setup + embeddings table
        └── kong.yml              # API gateway configuration
```

## Quick Start

### Option 1: Use the Start Script (Recommended)

```bash
./docker-start.sh
```

This script will:
1. Check if Docker is running
2. Create `.env.local` from template if needed
3. Start all services
4. Show next steps

### Option 2: Manual Start

```bash
# 1. Copy environment template
cp .env.local.example .env.local

# 2. Edit .env.local and update passwords/secrets
nano .env.local

# 3. Start services
docker-compose up -d

# 4. Pull LLM models
docker exec -it ollama ollama pull nomic-embed-text
docker exec -it ollama ollama pull llama3.2
```

## Access URLs

Once running, access services at:

| Service | URL | Description |
|---------|-----|-------------|
| Open WebUI | http://localhost:3030 | Chat interface |
| Supabase Studio | http://localhost:54323 | Database UI |
| n8n | http://localhost:5678 | Workflow automation |

## Common Commands

```bash
# Start all services
docker-compose up -d

# View logs
docker-compose logs -f

# Stop services
docker-compose down

# Pull an LLM model
docker exec -it ollama ollama pull <model-name>

# List downloaded models
docker exec -it ollama ollama list

# Check service status
docker-compose ps

# Access PostgreSQL
docker exec -it supabase-db psql -U postgres

# Restart a specific service
docker-compose restart ollama
```

## Document Ingestion

Simply drop files into `docker/documents/`:

```bash
cp ~/my-document.txt docker/documents/
```

The n8n workflow will automatically:
1. Detect the file
2. Extract text
3. Generate embeddings
4. Store in Supabase

View processing status at http://localhost:5678

## Troubleshooting

### Services won't start
```bash
# Check Docker is running
docker info

# View error logs
docker-compose logs
```

### Can't connect to services
```bash
# Check which ports are in use
lsof -i :3030

# Verify all services are up
docker-compose ps
```

### Models not showing in Open WebUI
```bash
# List models
docker exec -it ollama ollama list

# If empty, pull models
docker exec -it ollama ollama pull llama3.2
```

## Full Documentation

See `DOCKER_SETUP.md` for:
- Complete setup instructions
- RAG configuration
- Advanced troubleshooting
- Production deployment guide
- Integration with your React app

## Architecture

```
┌─────────────┐
│   User      │
└──────┬──────┘
       │
       ├──────────► Open WebUI (:3030)
       │                 │
       │                 ├──► Ollama (:11434)
       │                 │      └─► LLM Models
       │                 │
       │                 └──► Supabase API (:54321)
       │                        └─► PostgreSQL + pgvector
       │
       ├──────────► n8n (:5678)
       │                 │
       │                 ├──► Watch documents/
       │                 ├──► Ollama (embeddings)
       │                 └──► Supabase (storage)
       │
       └──────────► Supabase Studio (:54323)
                         └─► Database Management
```

## Notes

- **Separate from Production**: This local environment is independent of your hosted Supabase instance at `gmrxyudbtqpcrjurxdsf.supabase.co`
- **Data Persistence**: All data is stored in Docker volumes and persists across restarts
- **Apple Silicon**: Ollama uses Metal acceleration automatically on M1/M2/M3/M4 Macs
- **Resource Usage**: Expect ~8GB RAM usage with one 7B model loaded

## Next Steps

1. ✅ Read `DOCKER_SETUP.md` for complete documentation
2. ✅ Configure `.env.local` with secure credentials
3. ✅ Start services with `./docker-start.sh`
4. ✅ Pull LLM models
5. ✅ Test document ingestion
6. 🚀 Build AI-powered features!

## Support

For issues:
1. Check logs: `docker-compose logs [service]`
2. Verify status: `docker-compose ps`
3. Consult: `DOCKER_SETUP.md`
