"""RetailLens: RAG Chatbot for SEC 10-K Analysis on Snowflake Cortex.

Answers questions over Walmart, Target and Costco 10-K filings with page citations.

Runs in Streamlit in Snowflake (container runtime).
Retrieval: Cortex Search service SEC_RAG_DB.APP.SEC_SEARCH
Generation: AI_COMPLETE with llama3.1-70b
"""
import pandas as pd
import streamlit as st
from snowflake.core import Root

session = st.connection("snowflake").session()

svc = (Root(session).databases["SEC_RAG_DB"]
       .schemas["APP"].cortex_search_services["SEC_SEARCH"])
MODEL = "llama3.1-70b"
COMPANIES = ["Walmart", "Target", "Costco"]
COLS = ["chunk_text", "company", "page_number"]

st.title("📊 RetailLens: SEC 10-K Chatbot")
st.caption("Ask about Walmart, Target & Costco 10-Ks. Answers cite pages.")

with st.sidebar:
    company = st.selectbox("Company filter", ["All"] + COMPANIES)
    k = st.slider("Chunks to retrieve", 3, 10, 5)
    if st.button("Clear chat"):
        st.session_state.messages = []
    run_eval = st.button("Run evaluation")

if "messages" not in st.session_state:
    st.session_state.messages = []

for m in st.session_state.messages:
    with st.chat_message(m["role"]):
        st.markdown(m["content"])


def llm(prompt):
    """Call a Cortex LLM with bound parameters (no SQL injection)."""
    sql = "SELECT AI_COMPLETE(?, ?)::STRING"
    return session.sql(sql, params=[MODEL, prompt]).collect()[0][0]


def rewrite(q, history):
    """Turn follow-ups like 'What about Walmart?' into standalone questions."""
    if not history:
        return q
    past = "\n".join(f'{m["role"]}: {m["content"][:300]}' for m in history[-4:])
    return llm(f"""Rewrite the latest question as a standalone question,
using the chat history to fill in missing details such as company names.
Return ONLY the rewritten question.

HISTORY:
{past}

LATEST QUESTION: {q}
STANDALONE QUESTION:""").strip()


def retrieve(q):
    """Hybrid search; runs one filtered search per company mentioned so that
    comparison questions get chunks from every company."""
    if company != "All":
        targets = [company]
    else:
        targets = [c for c in COMPANIES if c.lower() in q.lower()]
    if not targets:
        return svc.search(query=q, columns=COLS, limit=k).results
    per = max(3, k // len(targets))
    out = []
    for c in targets:
        out += svc.search(query=q, columns=COLS, limit=per,
                          filter={"@eq": {"company": c}}).results
    return out


def generate(q, chunks):
    """Grounded answer with citations, units and refusal rules."""
    context = "\n\n---\n\n".join(c["chunk_text"] for c in chunks)
    return llm(f"""You are a financial analyst assistant.
Answer ONLY from the 10-K context below. Cite each fact with the REAL company
name, e.g., (Walmart 10-K, p. 21) - never write the word "Company".
For every number, state the unit (e.g., $ millions) and the fiscal year.
If the question mentions several companies, answer for EACH one; if one is
missing from the context, say so explicitly.
If the answer is not in the context, say you could not find it in the filings.

CONTEXT:
{context}

QUESTION: {q}
ANSWER:""")


# ---------------- Chat ----------------
if q := st.chat_input("Ask about the 10-K filings..."):
    history = st.session_state.messages.copy()
    st.session_state.messages.append({"role": "user", "content": q})
    with st.chat_message("user"):
        st.markdown(q)
    with st.chat_message("assistant"):
        with st.spinner("Searching filings..."):
            sq = rewrite(q, history)
            chunks = retrieve(sq)
            ans = generate(sq, chunks)
        if sq != q:
            st.caption(f"🔎 Searched for: {sq}")
        st.markdown(ans)
        with st.expander("📄 Sources"):
            for c in chunks:
                st.markdown(f"**{c['company']} 10-K, p. {c['page_number']}**: "
                            f"{c['chunk_text'][:250]}...")
    st.session_state.messages.append({"role": "assistant", "content": ans})


# ---------------- Evaluation ----------------
if run_eval:
    df = session.table("SEC_RAG_DB.APP.EVAL_QA").to_pandas()
    rows, bar = [], st.progress(0.0, text="Evaluating...")
    for i, r in df.iterrows():
        chunks = retrieve(r.QUESTION)
        if pd.isna(r.PAGE_NUMBER):
            hit = None
        else:
            hit = any(c["company"] == r.COMPANY and
                      int(float(c["page_number"])) == int(r.PAGE_NUMBER)
                      for c in chunks)
        ans = generate(r.QUESTION, chunks)
        verdict = llm(f"""You are grading a chatbot.
QUESTION: {r.QUESTION}
EXPECTED ANSWER: {r.EXPECTED_ANSWER}
CHATBOT ANSWER: {ans}
Rules:
- If expected is 'Not found in the filings', CORRECT only if the chatbot says it could not find it.
- If expected is Yes/No, CORRECT if the chatbot gives the same Yes/No.
- If expected is a number, CORRECT if the chatbot gives the same number
  (ignore formatting and units like "million").
- Otherwise CORRECT if the chatbot includes the key facts. Extra detail is fine.
Reply with exactly one word: CORRECT or INCORRECT.""")
        rows.append({"question": r.QUESTION, "expected": r.EXPECTED_ANSWER,
                     "answer": ans, "retrieval_hit": hit,
                     "correct": "INCORRECT" not in verdict.upper(), "k": k})
        bar.progress((i + 1) / len(df))
    res = pd.DataFrame(rows)
    hits = res["retrieval_hit"].dropna().astype(bool)
    c1, c2 = st.columns(2)
    c1.metric("Retrieval hit rate", f"{hits.mean():.0%}")
    c2.metric("Answer accuracy", f"{res['correct'].mean():.0%}")
    st.dataframe(res)
    session.create_dataframe(res).write.save_as_table(
        "SEC_RAG_DB.APP.EVAL_RESULTS", mode="append")
