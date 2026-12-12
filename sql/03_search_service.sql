-- 03_search_service.sql
-- Builds a managed hybrid (vector + keyword + rerank) search index over the chunks.

USE ROLE ACCOUNTADMIN;
USE WAREHOUSE RAG_WH;
USE SCHEMA SEC_RAG_DB.APP;

CREATE OR REPLACE CORTEX SEARCH SERVICE SEC_SEARCH
  ON chunk_text
  ATTRIBUTES company, file_name, page_number
  WAREHOUSE = RAG_WH
  TARGET_LAG = '1 day'
  AS (
    SELECT chunk_text, company, file_name, page_number
    FROM DOC_CHUNKS
  );

-- Test a filtered search
SELECT PARSE_JSON(
  SNOWFLAKE.CORTEX.SEARCH_PREVIEW(
    'SEC_RAG_DB.APP.SEC_SEARCH',
    '{"query": "inventory and supply chain risks",
      "columns": ["chunk_text", "company", "page_number"],
      "filter": {"@eq": {"company": "Target"}},
      "limit": 3}'
  )
)['results'] AS results;
