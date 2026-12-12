-- 02_parse_chunk.sql
-- Parses each PDF page with AI_PARSE_DOCUMENT, then splits pages into overlapping chunks.

USE ROLE ACCOUNTADMIN;
USE WAREHOUSE RAG_WH;
USE SCHEMA SEC_RAG_DB.APP;

-- 1) One row per PDF page (LAYOUT mode keeps tables and headings as Markdown)
CREATE OR REPLACE TABLE PARSED_PAGES AS
SELECT
  RELATIVE_PATH AS file_name,
  CASE
    WHEN RELATIVE_PATH ILIKE '%walmart%' THEN 'Walmart'
    WHEN RELATIVE_PATH ILIKE '%target%'  THEN 'Target'
    WHEN RELATIVE_PATH ILIKE '%cost%'    THEN 'Costco'
  END AS company,
  p.value:index::INT + 1 AS page_number,
  p.value:content::STRING AS page_text
FROM DIRECTORY(@DOCS),
LATERAL FLATTEN(
  input => AI_PARSE_DOCUMENT(
    TO_FILE('@DOCS', RELATIVE_PATH),
    {'mode': 'LAYOUT', 'page_split': TRUE}
  ):pages
) p;

SELECT company, COUNT(*) AS pages FROM PARSED_PAGES GROUP BY company;

-- 2) Chunk each page: 1,500 characters with 200 characters of overlap.
--    The company and page are prefixed so retrieval and citations stay accurate.
CREATE OR REPLACE TABLE DOC_CHUNKS AS
SELECT
  file_name, company, page_number,
  c.index AS chunk_index,
  company || ' 10-K, page ' || page_number || ': '
    || c.value::STRING AS chunk_text
FROM PARSED_PAGES,
LATERAL FLATTEN(
  input => SNOWFLAKE.CORTEX.SPLIT_TEXT_RECURSIVE_CHARACTER(
    page_text, 'markdown', 1500, 200)
) c
WHERE LENGTH(page_text) > 50;

SELECT company, COUNT(*) AS chunks FROM DOC_CHUNKS GROUP BY company;
