# 📊 RetailLens: RAG Chatbot for SEC 10-K Analysis on Snowflake Cortex

RetailLens is a retrieval-augmented generation (RAG) chatbot that answers questions about the annual reports (Form 10-K) of **Walmart, Target and Costco**, with a page citation for every fact. Everything runs inside Snowflake: document parsing, chunking, hybrid search, LLM generation, the chat app and the evaluation.

![App screenshot](docs/images/app_answer.png)

## Why this project

10-K filings run to 70–100+ pages of dense financial and legal text. Analysts, investors and strategy teams spend hours searching them. RetailLens lets them ask plain-English questions such as *"Compare Walmart's and Target's cybersecurity risks"* and get a grounded answer in seconds, with citations they can check.

It also shows why grounding matters. Asked the same question **without retrieval**, the LLM invented a fiscal year, page numbers and direct quotes. **With RAG**, every claim was cited to the real page.

## Architecture

```mermaid
flowchart LR
    A[10-K PDFs<br/>Walmart · Target · Costco] --> B[Snowflake Stage<br/>SSE encrypted]
    B --> C[AI_PARSE_DOCUMENT<br/>LAYOUT mode · 267 pages]
    C --> D[SPLIT_TEXT_RECURSIVE_CHARACTER<br/>1,500 chars / 200 overlap · 971 chunks]
    D --> E[(Cortex Search Service<br/>hybrid vector + keyword + rerank)]
    U[User question] --> R[Query rewrite<br/>AI_COMPLETE]
    R --> P[Per-company retrieval<br/>metadata filters]
    P --> E
    E --> G[AI_COMPLETE · llama3.1-70b<br/>grounded prompt]
    G --> S[Streamlit in Snowflake<br/>answer + sources]
```

| Layer | Snowflake feature |
|---|---|
| Storage | Internal stage with directory table |
| Parsing | `AI_PARSE_DOCUMENT` (LAYOUT mode, page split) |
| Chunking | `SNOWFLAKE.CORTEX.SPLIT_TEXT_RECURSIVE_CHARACTER` |
| Retrieval | Cortex Search (managed embeddings, hybrid search, reranking, attribute filters) |
| Generation | `AI_COMPLETE` with `llama3.1-70b` |
| App | Streamlit in Snowflake (container runtime) |
| Evaluation | Synthetic test set plus LLM-as-judge, logged to a table |

## Features

- **Page-level citations**: every chunk keeps its company and page number, so answers cite sources like *(Target 10-K, p. 21)*.
- **Sources panel**: shows the exact chunks used for each answer.
- **Follow-up handling**: an LLM rewrites follow-ups such as *"What about Walmart?"* into standalone questions before searching.
- **Per-company retrieval**: comparison questions run one filtered search per company, so a single company can't crowd out the others.
- **Refusals**: questions outside the filings (for example, *"What was Amazon's revenue?"*) get "could not find it in the filings" instead of a made-up answer.
- **Safe SQL**: user input reaches the LLM only through bound parameters.
- **Built-in evaluation**: one click runs the full test set and logs results to `EVAL_RESULTS`.

## Results

**Data pipeline:** 3 filings → 267 pages → 971 searchable chunks.

**Evaluation** (32 questions: 29 synthetic questions generated from random chunks, plus 3 out-of-scope questions), k = 5:

| Metric | Result |
|---|---|
| Retrieval hit rate (correct company + page in top-k) | **100%** |
| Answer accuracy (manually verified) | **97%** (31/32) |
| Out-of-scope refusals | **3/3** |

### What the evaluation taught me

| Issue found | Fix |
|---|---|
| All top-5 chunks came from one company on comparison questions | Per-company filtered retrieval |
| Follow-up questions retrieved nothing useful | LLM query rewriting using chat history |
| Answers cited "(Company 10-K, p. N)", copying the prompt placeholder | Prompt requires the real company name |
| Numbers given without units | Prompt requires units and fiscal year (only partly followed) |
| LLM judge marked correct Yes/No and number answers as wrong (first run: 84%) | Added question-type grading rules; verified the results by hand |
| Recalibrated judge became slightly lenient (scored 100%, one real miss) | Reported the manually verified 97% |

### Hallucination comparison

| | Without retrieval | With RAG |
|---|---|---|
| Fiscal year | Invented (FY ended Jan 30, 2022) | Correct filing |
| Page numbers | Invented (pp. 14–17) | Real pages (p. 21 and others) |
| Quotes | Fabricated | Taken from retrieved text |

**With RAG** (grounded, cited):

![RAG answer](docs/images/rag_answer.png)

**Without retrieval** (hallucinated):

![No-RAG answer](docs/images/no_rag_answer.png)

## Repository structure

```
sql/
  01_setup.sql            warehouse, database, schema, stage, Cortex smoke test
  02_parse_chunk.sql      PDF parsing and chunking
  03_search_service.sql   Cortex Search service and a test query
  04_rag_sql.sql          RAG in pure SQL, plus a no-retrieval baseline
  05_eval.sql             synthetic evaluation set
app/
  streamlit_app.py        chat app, query rewriting, retrieval, evaluation
  pyproject.toml          app dependencies (adds snowflake-core)
data/
  README.md               links to the source 10-K PDFs (PDFs are not committed)
docs/images/              screenshots
```

## How to run it

1. **Snowflake account**: a trial works. Choose Enterprise edition on AWS in a US region. Add a payment method so Cortex AI features are enabled.
2. **Data**: download the latest 10-K / annual report PDFs from Walmart, Target and Costco investor relations or [SEC EDGAR](https://www.sec.gov/edgar/search/). The PDFs are not included in this repo; exact links are in [`data/README.md`](data/README.md).
3. Run `sql/01_setup.sql`, then upload the PDFs to the `DOCS` stage (Catalog → SEC_RAG_DB → APP → Stages → DOCS → + Files).
4. Run `02_parse_chunk.sql`, then `03_search_service.sql`, then `04_rag_sql.sql`.
5. Create a Streamlit app in Workspaces at `SEC_RAG_DB.APP` using warehouse `RAG_WH`. Under **Settings → Artifact repositories**, select the Snowflake-managed PyPI repository. Add `snowflake-core` to `pyproject.toml` and paste in `app/streamlit_app.py`.
6. Run `05_eval.sql`, then click **Run evaluation** in the app.

> Notes: model access is governed by role-based access control, so `mistral-large2` was not available to the trial role and `llama3.1-70b` was used. Trial accounts have no external internet access, so Python packages must come from the Snowflake-managed artifact repository.

## Limitations and next steps

- The synthetic questions share wording with their source chunks, which inflates retrieval scores. A hand-written, harder test set would be more realistic.
- Company detection uses keyword matching, so a question like "What is their *target* margin?" would wrongly match Target.
- Figures in tables can lose structure when chunked. Table-aware chunking or Cortex Analyst over extracted financial tables would help.
- Next: try `k` and chunk-size variations, a larger model, and multi-year filings for trend questions.

## Tech stack

Snowflake Cortex (AI_PARSE_DOCUMENT, Cortex Search, AI_COMPLETE) · Snowpark Python · Streamlit in Snowflake · SQL · Llama 3.1 70B

---
*Data source: public SEC Form 10-K filings. This is a portfolio project, not financial advice.*
