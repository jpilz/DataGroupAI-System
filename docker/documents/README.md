# Document Ingestion Folder

This folder is monitored by the n8n workflow for automatic document processing.

## How It Works

1. **Drop documents here** - Simply copy or move files into this folder
2. **Automatic processing** - n8n watches this folder and automatically:
   - Detects new files
   - Extracts text content
   - Splits into manageable chunks
   - Generates vector embeddings using Ollama
   - Stores in Supabase with pgvector for semantic search

3. **Query your documents** - Use Open WebUI with RAG enabled to ask questions about your documents

## Supported File Types

Currently supported formats:
- `.txt` - Plain text files
- `.md` - Markdown documents
- `.json` - JSON files
- `.csv` - CSV/spreadsheet data

**Coming soon**: PDF, DOCX, HTML support (requires additional n8n node configuration)

## Example Usage

```bash
# Copy a document for processing
cp ~/my-document.txt ./docker/documents/

# Check processing status
# Visit: http://localhost:5678 (n8n) → Executions

# View ingested data
# Visit: http://localhost:54323 (Supabase Studio) → ai.document_embeddings
```

## Tips

- **Naming**: Use descriptive filenames - they're stored as metadata
- **Size**: Keep individual files under 10MB for best performance
- **Organization**: The system stores each document's chunks separately
- **Duplicates**: Re-adding the same filename will update existing chunks

## Troubleshooting

If documents aren't being processed:

1. Check n8n workflow is active: http://localhost:5678
2. View workflow executions for errors
3. Verify Ollama models are downloaded: `docker exec -it ollama ollama list`
4. Check file permissions are readable by Docker

## Testing

Add this test file to verify the pipeline works:

```bash
echo "This is a test document for the AI ingestion pipeline. It should be processed automatically." > ./docker/documents/test.txt
```

Then check n8n executions and Supabase to see the processed chunks.
