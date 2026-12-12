-- 01_setup.sql
-- Creates the warehouse, database, schema and stage, then tests Cortex access.

USE ROLE ACCOUNTADMIN;

CREATE WAREHOUSE IF NOT EXISTS RAG_WH
  WAREHOUSE_SIZE = 'XSMALL' AUTO_SUSPEND = 60 AUTO_RESUME = TRUE;
USE WAREHOUSE RAG_WH;

CREATE DATABASE IF NOT EXISTS SEC_RAG_DB;
CREATE SCHEMA IF NOT EXISTS SEC_RAG_DB.APP;
USE SCHEMA SEC_RAG_DB.APP;

-- Server-side encryption is required for AI_PARSE_DOCUMENT
CREATE STAGE IF NOT EXISTS DOCS
  DIRECTORY = (ENABLE = TRUE)
  ENCRYPTION = (TYPE = 'SNOWFLAKE_SSE');

-- Smoke test: confirms the role can call a Cortex LLM
SELECT AI_COMPLETE('llama3.1-70b',
  'Explain retrieval-augmented generation in one sentence.');

-- After uploading the 10-K PDFs to @DOCS:
ALTER STAGE DOCS REFRESH;
SELECT RELATIVE_PATH, SIZE FROM DIRECTORY(@DOCS);
