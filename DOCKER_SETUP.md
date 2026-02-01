# Docker AI Environment Setup Guide

Complete local development environment with Ollama, Open WebUI, Supabase (with pgvector), and n8n for document ingestion and RAG (Retrieval Augmented Generation).

## Table of Contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Quick Start](#quick-start)
- [Detailed Setup](#detailed-setup)
- [Service Access URLs](#service-access-urls)
- [Document Ingestion](#document-ingestion)
- [Using the Chat Interface](#using-the-chat-interface)
- [Troubleshooting](#troubleshooting)
- [Advanced Configuration](#advanced-configuration)

## Overview

This Docker Compose setup provides:

- **Ollama**: Local LLM runtime with Apple Silicon Metal acceleration
- **Open WebUI**: ChatGPT-like interface with RAG capabilities
- **Supabase**: Full self-hosted stack with PostgreSQL + pgvector
- **n8n**: Workflow automation for document processing

## Prerequisites

1. **Docker Desktop** for Mac (latest version)
   - Download: https://www.docker.com/products/docker-desktop
   - Ensure it's running before starting

2. **System Requirements**
   - macOS with Apple Silicon (M1/M2/M3/M4)
   - 16GB RAM minimum (32GB recommended)
   - 20GB free disk space for models and data

3. **Configure Docker Resources**
   - Open Docker Desktop → Settings → Resources
   - Set Memory: 8GB minimum (12GB+ recommended)
   - Set Disk: 60GB minimum

## Quick Start

### 1. Configure Environment Variables

First, customize your `.env.local` file with secure passwords:

```bash
# Edit the .env.local file and replace the placeholder values
nano .env.local
```

**IMPORTANT**: Change these values:
- `POSTGRES_PASSWORD`: Your PostgreSQL password
- `JWT_SECRET`: Generate with `openssl rand -base64 32`
- `WEBUI_SECRET_KEY`: Generate with `openssl rand -base64 32`

### 2. Start All Services

```bash
# Start all services in detached mode
docker-compose up -d

# View logs to ensure everything started correctly
docker-compose logs -f
```

First startup takes 5-10 minutes as Docker pulls all images.

### 3. Pull LLM Models

Once Ollama is running, pull the models you need:

```bash
# Pull embedding model (required for RAG)
docker exec -it ollama ollama pull nomic-embed-text

# Pull a chat model (choose one or more)
docker exec -it ollama ollama pull llama3.2        # 7B, fast, good quality
docker exec -it ollama ollama pull mistral         # 7B, alternative
docker exec -it ollama ollama pull codellama       # 7B, optimized for code
docker exec -it ollama ollama pull llama3.2:70b    # 70B, highest quality (requires 64GB+ RAM)
```

**Model Download Sizes**:
- nomic-embed-text: ~275MB
- llama3.2 (7B): ~4.7GB
- mistral: ~4.1GB
- codellama: ~3.8GB

### 4. Initialize Supabase

The database initializes automatically with the `init.sql` script. Verify it worked:

```bash
# Check if pgvector is installed
docker exec -it supabase-db psql -U postgres -c "SELECT * FROM pg_extension WHERE extname='vector';"

# Check if the embeddings table exists
docker exec -it supabase-db psql -U postgres -c "\dt ai.*"
```

You should see the `ai.document_embeddings` table listed.

### 5. Access Services

Open your browser and visit:

- **Open WebUI**: http://localhost:3030 (Chat interface)
- **Supabase Studio**: http://localhost:54323 (Database management)
- **n8n**: http://localhost:5678 (Workflow automation)

## Detailed Setup

### Open WebUI Initial Setup

1. Visit http://localhost:3030
2. Create your admin account (first user becomes admin)
3. Go to Settings → Connections
4. Verify Ollama connection shows "Connected" at http://ollama:11434
5. In Settings → Models, you should see your downloaded models

### Supabase Studio Setup

1. Visit http://localhost:54323
2. Connection details are in `.env.local`
3. Navigate to "Table Editor" → Schema: `ai`
4. You should see `document_embeddings` table
5. Test the database:
   - Go to SQL Editor
   - Run: `SELECT * FROM ai.get_document_stats();`
   - Should return stats (initially zeros)

### n8n Workflow Setup

1. Visit http://localhost:5678
2. Create your n8n account
3. Import the document ingestion workflow:
   - Click "+" → "Import from File"
   - Select: `docker/n8n/workflows/document-ingestion-workflow.json`
4. Configure PostgreSQL credentials:
   - Credentials → Add Credential → Postgres
   - Host: `supabase-db`
   - Port: `5432`
   - Database: `postgres`
   - User: `postgres`
   - Password: (from `.env.local`)
   - Save as "Supabase Local"
5. Activate the workflow (toggle switch to ON)

## Service Access URLs

| Service | URL | Purpose |
|---------|-----|---------|
| Open WebUI | http://localhost:3030 | Chat with LLMs, RAG queries |
| Supabase Studio | http://localhost:54323 | Database management UI |
| Supabase API | http://localhost:54321 | REST API endpoint |
| PostgreSQL | localhost:54322 | Direct DB connection |
| Ollama API | http://localhost:11434 | LLM API endpoint |
| n8n | http://localhost:5678 | Workflow automation |

## Document Ingestion

### Automatic Ingestion via n8n

1. Drop documents into the `docker/documents/` folder:
   ```bash
   cp ~/your-document.pdf docker/documents/
   ```

2. The n8n workflow automatically:
   - Detects the new file
   - Extracts text content
   - Splits into 512-token chunks with 50-token overlap
   - Generates embeddings using Ollama
   - Stores in Supabase with pgvector

3. Check processing status:
   - n8n: http://localhost:5678 → Executions
   - Database: Supabase Studio → Table Editor → `ai.document_embeddings`

### Supported File Types

Currently supported:
- `.txt` - Plain text
- `.md` - Markdown
- `.json` - JSON files
- `.csv` - CSV files

**Note**: PDF processing requires additional configuration in n8n (see Advanced Configuration).

### Manual Document Upload

You can also insert documents directly via SQL:

```sql
-- Example: Insert a test document chunk
INSERT INTO ai.document_embeddings 
  (document_name, document_type, chunk_index, chunk_text, chunk_tokens, embedding)
VALUES 
  ('test.txt', 'txt', 0, 'This is a test document.', 5, 
   (SELECT embedding FROM ai.generate_test_embedding('This is a test document.')));
```

## Using the Chat Interface

### Basic Chat

1. Open http://localhost:3030
2. Select a model from the dropdown
3. Start chatting

### RAG (Retrieval Augmented Generation)

To use your ingested documents in conversations:

1. In Open WebUI, go to Settings → Documents
2. Enable "Document Search"
3. Configure vector database connection:
   - Type: PostgreSQL with pgvector
   - Connection: `postgresql://postgres:${POSTGRES_PASSWORD}@supabase-db:5432/postgres`
   - Table: `ai.document_embeddings`
   - Embedding column: `embedding`

4. Now when you chat, the system will:
   - Search your documents for relevant context
   - Include that context in the prompt
   - Generate responses based on your documents

### Testing RAG

```bash
# 1. Add a test document
echo "The capital of France is Paris." > docker/documents/test.txt

# 2. Wait for processing (check n8n executions)

# 3. In Open WebUI, ask:
"What is the capital of France?"

# The response should reference your document
```

## Troubleshooting

### Services Won't Start

```bash
# Check service status
docker-compose ps

# View logs for a specific service
docker-compose logs ollama
docker-compose logs supabase-db
docker-compose logs open-webui

# Restart all services
docker-compose restart

# Complete reset (WARNING: Deletes all data)
docker-compose down -v
docker-compose up -d
```

### Ollama Models Not Showing

```bash
# Check if Ollama is running
docker exec -it ollama ollama list

# If empty, pull models again
docker exec -it ollama ollama pull llama3.2
```

### Database Connection Issues

```bash
# Test database connection
docker exec -it supabase-db psql -U postgres -c "SELECT version();"

# Check if init.sql ran
docker exec -it supabase-db psql -U postgres -c "\dx"
# Should show uuid-ossp, pgcrypto, and vector extensions

# Manually run init if needed
docker exec -i supabase-db psql -U postgres < docker/supabase/init.sql
```

### n8n Workflow Fails

Common issues:

1. **PostgreSQL credentials**: Verify in n8n → Credentials → Postgres
2. **Ollama not ready**: Ensure models are pulled
3. **File permissions**: Check `docker/documents/` is readable

Debug workflow:
- n8n → Workflow → Click "Execute Workflow"
- Check each node's output
- View error messages in node execution details

### Open WebUI Can't Connect to Ollama

```bash
# Test Ollama from Open WebUI container
docker exec -it open-webui curl http://ollama:11434/api/tags

# Should return list of models
# If connection refused, restart Ollama:
docker-compose restart ollama
```

### Port Already in Use

If ports are already taken:

```bash
# Find what's using the port
lsof -i :3030  # or whatever port

# Kill the process or change ports in docker-compose.yml
# Example: Change "3030:8080" to "3031:8080"
```

### Performance Issues

For Apple Silicon Macs:

```bash
# Check if Metal acceleration is working
docker exec -it ollama ollama run llama3.2 "Test" --verbose

# Should show GPU utilization
# If slow, check Docker Desktop resource allocation
```

### Out of Memory

```bash
# Check Docker memory usage
docker stats

# Increase Docker memory:
# Docker Desktop → Settings → Resources → Memory → 12GB+

# Or use smaller models:
docker exec -it ollama ollama pull llama3.2:1b  # Tiny 1B model
```

## Advanced Configuration

### Custom Models

Add custom models to Ollama:

```bash
# Pull any model from Ollama library
docker exec -it ollama ollama pull <model-name>

# List available models: https://ollama.com/library
```

### PDF Processing in n8n

To enable PDF processing:

1. Install PDF parsing node in n8n
2. Update workflow to use "Extract from File" node
3. Configure for PDF text extraction

### Environment-Specific Settings

Create separate env files:

```bash
# Development
.env.local

# Production (if deploying to a server)
.env.production
```

Use: `docker-compose --env-file .env.production up -d`

### Backing Up Data

```bash
# Backup all volumes
docker run --rm -v boardsui_supabase-db-data:/data -v $(pwd)/backups:/backup ubuntu tar czf /backup/db-backup.tar.gz /data

# Restore
docker run --rm -v boardsui_supabase-db-data:/data -v $(pwd)/backups:/backup ubuntu tar xzf /backup/db-backup.tar.gz -C /
```

### Using with Your React App

To connect your existing React app to the local Supabase:

```typescript
// src/lib/supabase-local.ts
import { createClient } from '@supabase/supabase-js';

const supabaseUrl = 'http://localhost:54321';
const supabaseAnonKey = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9...'; // From .env.local

export const supabaseLocal = createClient(supabaseUrl, supabaseAnonKey);
```

Switch between hosted and local based on environment:

```typescript
// src/lib/supabase.ts
const isLocal = import.meta.env.MODE === 'local';
export const supabase = isLocal ? supabaseLocal : supabaseHosted;
```

### RAG Query Example

Direct SQL query for semantic search:

```sql
-- Search documents similar to a query
SELECT 
  document_name,
  chunk_text,
  chunk_index,
  similarity
FROM ai.search_documents(
  query_embedding := (
    -- First get embedding for your query from Ollama
    SELECT embedding FROM ai.document_embeddings LIMIT 1
  ),
  match_threshold := 0.7,
  match_count := 5
);
```

### Production Deployment

For production use:

1. Generate secure JWT secrets
2. Use proper SSL/TLS certificates
3. Configure proper authentication
4. Set up regular backups
5. Use Docker secrets instead of `.env.local`
6. Consider managed services for scaling

## Monitoring

### Check System Health

```bash
# All services status
docker-compose ps

# Resource usage
docker stats

# Logs for all services
docker-compose logs --tail=50 -f

# Check disk usage
docker system df
```

### Database Statistics

```sql
-- In Supabase Studio SQL Editor
SELECT * FROM ai.get_document_stats();

-- View all documents
SELECT * FROM ai.documents_summary;

-- Check vector index size
SELECT pg_size_pretty(pg_relation_size('ai.document_embeddings_embedding_idx'));
```

## Stopping and Cleanup

```bash
# Stop all services (data persists)
docker-compose down

# Stop and remove volumes (deletes all data)
docker-compose down -v

# Remove unused Docker resources
docker system prune -a
```

## Additional Resources

- [Ollama Documentation](https://ollama.ai/docs)
- [Open WebUI Documentation](https://docs.openwebui.com)
- [Supabase Self-Hosting](https://supabase.com/docs/guides/self-hosting)
- [n8n Documentation](https://docs.n8n.io)
- [pgvector Documentation](https://github.com/pgvector/pgvector)

## Support

For issues specific to this setup, check:

1. Docker logs: `docker-compose logs [service-name]`
2. Service health: `docker-compose ps`
3. Network connectivity: `docker network inspect boardsui_ai-network`

## Next Steps

1. ✅ Start all services
2. ✅ Pull LLM models
3. ✅ Create Open WebUI account
4. ✅ Import n8n workflow
5. ✅ Test document ingestion
6. ✅ Try RAG queries
7. 🚀 Build amazing AI applications!

---

**Note**: This environment is for local development and experimentation. Your existing hosted Supabase instance (at `gmrxyudbtqpcrjurxdsf.supabase.co`) remains separate and unaffected.
