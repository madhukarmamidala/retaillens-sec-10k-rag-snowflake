-- 05_eval.sql
-- Builds an evaluation set: synthetic Q&A pairs generated from random chunks
-- (so the correct company and page are known) plus out-of-scope questions.

USE ROLE ACCOUNTADMIN;
USE WAREHOUSE RAG_WH;
USE SCHEMA SEC_RAG_DB.APP;

CREATE OR REPLACE TABLE EVAL_RAW AS
SELECT company, page_number,
  AI_COMPLETE('llama3.1-70b',
    'Read this excerpt from a 10-K. Write ONE specific factual question '
    || 'an analyst might ask that this excerpt answers, and its short answer. '
    || 'The question must name the company. Return ONLY JSON like '
    || '{"question": "...", "answer": "..."}\n\nEXCERPT:\n' || chunk_text
  )::STRING AS raw
FROM DOC_CHUNKS
WHERE LENGTH(chunk_text) > 800
ORDER BY RANDOM()
LIMIT 30;

CREATE OR REPLACE TABLE EVAL_QA AS
SELECT company, page_number,
       j:question::STRING AS question,
       j:answer::STRING   AS expected_answer
FROM (SELECT *, TRY_PARSE_JSON(REGEXP_SUBSTR(raw, '\\{.*\\}', 1, 1, 's')) AS j
      FROM EVAL_RAW)
WHERE j IS NOT NULL;

-- Out-of-scope questions: the bot should refuse
INSERT INTO EVAL_QA VALUES
 ('None', NULL, 'What was Amazon''s revenue in fiscal 2025?', 'Not found in the filings'),
 ('None', NULL, 'Who is the CEO of Kroger?', 'Not found in the filings'),
 ('None', NULL, 'What is Netflix''s subscriber count?', 'Not found in the filings');

-- Remove weak or generic generated questions after reviewing them, e.g.:
DELETE FROM EVAL_QA WHERE question ILIKE '%Where can Walmart investors%';

SELECT * FROM EVAL_QA;

-- Evaluation runs are logged by the Streamlit app here:
-- SELECT * FROM SEC_RAG_DB.APP.EVAL_RESULTS;
