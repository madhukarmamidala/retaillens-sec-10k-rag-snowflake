-- 04_rag_sql.sql
-- The full RAG loop in one SQL query: retrieve -> augment -> generate.
-- Also includes a no-retrieval baseline to show hallucination.

USE ROLE ACCOUNTADMIN;
USE WAREHOUSE RAG_WH;
USE SCHEMA SEC_RAG_DB.APP;

-- RAG: grounded answer with page citations
WITH hits AS (
  SELECT LISTAGG(r.value:chunk_text::STRING, '\n\n---\n\n') AS context
  FROM TABLE(FLATTEN(input => PARSE_JSON(
    SNOWFLAKE.CORTEX.SEARCH_PREVIEW(
      'SEC_RAG_DB.APP.SEC_SEARCH',
      '{"query": "What supply chain risks does Target describe?",
        "columns": ["chunk_text"],
        "limit": 5}'
    ))['results'])) r
)
SELECT AI_COMPLETE('llama3.1-70b',
  'You are a financial analyst assistant. Answer ONLY using the context '
  || 'from SEC 10-K filings below. Cite the company and page number for '
  || 'each fact, like (Target 10-K, p. 21). If the answer is not in the '
  || 'context, say: I could not find that in the filings.'
  || '\n\nCONTEXT:\n' || context
  || '\n\nQUESTION: What supply chain risks does Target describe?'
  || '\n\nANSWER:'
) AS answer
FROM hits;

-- Baseline without retrieval (for comparison; expect invented pages and dates)
SELECT AI_COMPLETE('llama3.1-70b',
  'What supply chain risks does Target describe in its latest 10-K? Cite pages.');
