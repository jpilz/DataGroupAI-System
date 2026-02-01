-- Supabase Local Development Initialization
-- This script sets up pgvector and creates tables for document embeddings and RAG

-- Enable required extensions
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS "pgcrypto";
CREATE EXTENSION IF NOT EXISTS "vector";

-- ============================================================================
-- STEP 1: Create all roles first before any GRANT statements
-- ============================================================================

-- Create additional users needed by Supabase services
-- Note: PostgreSQL doesn't support environment variables in DO blocks
-- The password must match the POSTGRES_PASSWORD in your .env file
DO $$
DECLARE
    db_password TEXT := 'your-super-secret-postgres-password';
BEGIN
    -- Create anon role if it doesn't exist
    IF NOT EXISTS (SELECT FROM pg_catalog.pg_roles WHERE rolname = 'anon') THEN
        CREATE ROLE anon NOLOGIN NOINHERIT;
    END IF;
    
    -- Create authenticated role if it doesn't exist
    IF NOT EXISTS (SELECT FROM pg_catalog.pg_roles WHERE rolname = 'authenticated') THEN
        CREATE ROLE authenticated NOLOGIN NOINHERIT;
    END IF;
    
    -- Create service_role if it doesn't exist
    IF NOT EXISTS (SELECT FROM pg_catalog.pg_roles WHERE rolname = 'service_role') THEN
        CREATE ROLE service_role NOLOGIN NOINHERIT BYPASSRLS;
    END IF;
    
    -- Create authenticator user if it doesn't exist
    IF NOT EXISTS (SELECT FROM pg_catalog.pg_roles WHERE rolname = 'authenticator') THEN
        EXECUTE format('CREATE ROLE authenticator NOINHERIT LOGIN PASSWORD %L', db_password);
    END IF;
    
    -- Create supabase_auth_admin if it doesn't exist
    IF NOT EXISTS (SELECT FROM pg_catalog.pg_roles WHERE rolname = 'supabase_auth_admin') THEN
        EXECUTE format('CREATE ROLE supabase_auth_admin NOINHERIT LOGIN PASSWORD %L', db_password);
    END IF;
    
    -- Create supabase_storage_admin if it doesn't exist
    IF NOT EXISTS (SELECT FROM pg_catalog.pg_roles WHERE rolname = 'supabase_storage_admin') THEN
        EXECUTE format('CREATE ROLE supabase_storage_admin NOINHERIT LOGIN PASSWORD %L', db_password);
    END IF;
    
    -- Create supabase_admin if it doesn't exist
    IF NOT EXISTS (SELECT FROM pg_catalog.pg_roles WHERE rolname = 'supabase_admin') THEN
        EXECUTE format('CREATE ROLE supabase_admin NOINHERIT LOGIN PASSWORD %L', db_password);
    END IF;
END
$$;

-- Grant roles to authenticator
GRANT anon, authenticated, service_role TO authenticator;

-- Grant necessary database and schema permissions to admin roles
GRANT ALL ON DATABASE postgres TO supabase_admin, supabase_auth_admin, supabase_storage_admin, authenticator;
GRANT ALL ON SCHEMA public TO supabase_admin, supabase_auth_admin, supabase_storage_admin, authenticator;
GRANT ALL ON ALL TABLES IN SCHEMA public TO supabase_admin, supabase_auth_admin, supabase_storage_admin, authenticator;
GRANT ALL ON ALL SEQUENCES IN SCHEMA public TO supabase_admin, supabase_auth_admin, supabase_storage_admin, authenticator;
GRANT ALL ON ALL FUNCTIONS IN SCHEMA public TO supabase_admin, supabase_auth_admin, supabase_storage_admin, authenticator;

-- Set default privileges for future objects
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON TABLES TO supabase_admin, supabase_auth_admin, supabase_storage_admin, authenticator;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON SEQUENCES TO supabase_admin, supabase_auth_admin, supabase_storage_admin, authenticator;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON FUNCTIONS TO supabase_admin, supabase_auth_admin, supabase_storage_admin, authenticator;

-- ============================================================================
-- STEP 2: Create schemas and grant permissions
-- ============================================================================

-- Create all necessary Supabase schemas
CREATE SCHEMA IF NOT EXISTS auth;
CREATE SCHEMA IF NOT EXISTS storage;
CREATE SCHEMA IF NOT EXISTS realtime;
CREATE SCHEMA IF NOT EXISTS _realtime;
CREATE SCHEMA IF NOT EXISTS extensions;
CREATE SCHEMA IF NOT EXISTS graphql;
CREATE SCHEMA IF NOT EXISTS graphql_public;

-- Create a schema for AI/RAG functionality
CREATE SCHEMA IF NOT EXISTS ai;

-- Grant usage and creation permissions on all schemas
GRANT USAGE, CREATE ON SCHEMA auth TO supabase_auth_admin, postgres;
GRANT USAGE, CREATE ON SCHEMA storage TO supabase_storage_admin, postgres;
GRANT USAGE, CREATE ON SCHEMA realtime TO supabase_admin, postgres;
GRANT USAGE, CREATE ON SCHEMA _realtime TO supabase_admin, postgres;
GRANT USAGE ON SCHEMA extensions TO postgres;
GRANT USAGE ON SCHEMA graphql TO postgres;
GRANT USAGE ON SCHEMA graphql_public TO postgres, anon, authenticated;
GRANT USAGE ON SCHEMA ai TO postgres, anon, authenticated, service_role;

-- Grant all permissions on existing objects in these schemas
GRANT ALL ON ALL TABLES IN SCHEMA auth TO supabase_auth_admin, postgres;
GRANT ALL ON ALL SEQUENCES IN SCHEMA auth TO supabase_auth_admin, postgres;
GRANT ALL ON ALL FUNCTIONS IN SCHEMA auth TO supabase_auth_admin, postgres;

GRANT ALL ON ALL TABLES IN SCHEMA storage TO supabase_storage_admin, postgres;
GRANT ALL ON ALL SEQUENCES IN SCHEMA storage TO supabase_storage_admin, postgres;
GRANT ALL ON ALL FUNCTIONS IN SCHEMA storage TO supabase_storage_admin, postgres;

-- Create document_embeddings table for vector storage
CREATE TABLE IF NOT EXISTS ai.document_embeddings (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    
    -- Document metadata
    document_name TEXT NOT NULL,
    document_path TEXT,
    document_type TEXT, -- pdf, docx, txt, md, etc.
    
    -- Chunk information
    chunk_index INTEGER NOT NULL,
    chunk_text TEXT NOT NULL,
    chunk_tokens INTEGER,
    
    -- Vector embedding (768 dimensions for nomic-embed-text)
    embedding vector(768) NOT NULL,
    
    -- Additional metadata
    metadata JSONB DEFAULT '{}'::jsonb,
    
    -- Timestamps
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW(),
    
    -- Create a unique constraint on document and chunk
    CONSTRAINT unique_document_chunk UNIQUE (document_name, chunk_index)
);

-- Create an index for vector similarity search using HNSW (Hierarchical Navigable Small World)
-- This index dramatically speeds up similarity searches
CREATE INDEX IF NOT EXISTS document_embeddings_embedding_idx 
ON ai.document_embeddings 
USING hnsw (embedding vector_cosine_ops)
WITH (m = 16, ef_construction = 64);

-- Create indexes for common queries
CREATE INDEX IF NOT EXISTS document_embeddings_document_name_idx 
ON ai.document_embeddings(document_name);

CREATE INDEX IF NOT EXISTS document_embeddings_created_at_idx 
ON ai.document_embeddings(created_at DESC);

-- Create a GIN index on metadata for fast JSONB queries
CREATE INDEX IF NOT EXISTS document_embeddings_metadata_idx 
ON ai.document_embeddings USING gin(metadata);

-- Create a function to search for similar documents
CREATE OR REPLACE FUNCTION ai.search_documents(
    query_embedding vector(768),
    match_threshold float DEFAULT 0.7,
    match_count int DEFAULT 10
)
RETURNS TABLE (
    id UUID,
    document_name TEXT,
    chunk_text TEXT,
    chunk_index INTEGER,
    similarity float,
    metadata JSONB,
    created_at TIMESTAMPTZ
)
LANGUAGE plpgsql
AS $$
BEGIN
    RETURN QUERY
    SELECT
        de.id,
        de.document_name,
        de.chunk_text,
        de.chunk_index,
        1 - (de.embedding <=> query_embedding) AS similarity,
        de.metadata,
        de.created_at
    FROM ai.document_embeddings de
    WHERE 1 - (de.embedding <=> query_embedding) > match_threshold
    ORDER BY de.embedding <=> query_embedding
    LIMIT match_count;
END;
$$;

-- Create a function to get document statistics
CREATE OR REPLACE FUNCTION ai.get_document_stats()
RETURNS TABLE (
    total_documents BIGINT,
    total_chunks BIGINT,
    unique_documents BIGINT,
    avg_chunks_per_document NUMERIC,
    total_size_bytes BIGINT
)
LANGUAGE plpgsql
AS $$
BEGIN
    RETURN QUERY
    SELECT
        COUNT(*) AS total_documents,
        COUNT(*) AS total_chunks,
        COUNT(DISTINCT document_name) AS unique_documents,
        ROUND(COUNT(*)::numeric / NULLIF(COUNT(DISTINCT document_name), 0), 2) AS avg_chunks_per_document,
        SUM(LENGTH(chunk_text)) AS total_size_bytes
    FROM ai.document_embeddings;
END;
$$;

-- Create a function to delete a document and all its chunks
CREATE OR REPLACE FUNCTION ai.delete_document(doc_name TEXT)
RETURNS INTEGER
LANGUAGE plpgsql
AS $$
DECLARE
    deleted_count INTEGER;
BEGIN
    DELETE FROM ai.document_embeddings
    WHERE document_name = doc_name;
    
    GET DIAGNOSTICS deleted_count = ROW_COUNT;
    RETURN deleted_count;
END;
$$;

-- Create updated_at trigger function
CREATE OR REPLACE FUNCTION ai.update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Create trigger to automatically update updated_at
CREATE TRIGGER update_document_embeddings_updated_at
    BEFORE UPDATE ON ai.document_embeddings
    FOR EACH ROW
    EXECUTE FUNCTION ai.update_updated_at_column();

-- Grant permissions to authenticated users
GRANT ALL ON ai.document_embeddings TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION ai.search_documents TO authenticated, service_role, anon;
GRANT EXECUTE ON FUNCTION ai.get_document_stats TO authenticated, service_role, anon;
GRANT EXECUTE ON FUNCTION ai.delete_document TO authenticated, service_role;

-- Create RLS (Row Level Security) policies if needed
ALTER TABLE ai.document_embeddings ENABLE ROW LEVEL SECURITY;

-- Policy: Allow service_role to do everything
CREATE POLICY "Service role can do everything" 
ON ai.document_embeddings
FOR ALL
TO service_role
USING (true)
WITH CHECK (true);

-- Policy: Allow authenticated users to read all documents
CREATE POLICY "Authenticated users can read documents" 
ON ai.document_embeddings
FOR SELECT
TO authenticated, anon
USING (true);

-- Create a view for easy document browsing
CREATE OR REPLACE VIEW ai.documents_summary AS
SELECT 
    document_name,
    document_type,
    COUNT(*) as chunk_count,
    MIN(created_at) as first_seen,
    MAX(updated_at) as last_updated,
    JSONB_AGG(DISTINCT metadata) as all_metadata
FROM ai.document_embeddings
GROUP BY document_name, document_type
ORDER BY last_updated DESC;

-- Grant access to the view
GRANT SELECT ON ai.documents_summary TO authenticated, service_role, anon;

-- ============================================================================
-- Grant necessary permissions to admin roles
-- ============================================================================
GRANT ALL ON SCHEMA ai TO supabase_admin;
GRANT ALL ON ALL TABLES IN SCHEMA ai TO supabase_admin;
GRANT ALL ON ALL SEQUENCES IN SCHEMA ai TO supabase_admin;

-- Create a sample query helper comment
COMMENT ON FUNCTION ai.search_documents IS 
'Search for similar documents using vector similarity. 
Example: SELECT * FROM ai.search_documents(
    query_embedding := (SELECT embedding FROM ai.document_embeddings LIMIT 1),
    match_threshold := 0.7,
    match_count := 5
);';

-- Log completion
DO $$
BEGIN
    RAISE NOTICE 'Supabase local setup complete!';
    RAISE NOTICE 'pgvector extension enabled';
    RAISE NOTICE 'ai.document_embeddings table created with vector index';
    RAISE NOTICE 'Helper functions created: search_documents, get_document_stats, delete_document';
END
$$;
