# Data sources

The source PDFs are public SEC Form 10-K filings / annual reports. They are **not stored in this repo**: download them from the links below and upload them to the `SEC_RAG_DB.APP.DOCS` stage.

| Company | Document | Pages parsed | Chunks | Link |
|---|---|---|---|---|
| Walmart | 2026 Annual Report incl. Form 10-K (FY ended Jan 31, 2026) | 100 | 434 | [PDF](https://stock.walmart.com/_assets/_5bb4b0137bcb7c329b4b74e982c643dd/walmart/db/950/9988/annual_report/Walmart+2026+Annual+Report.pdf) |
| Target | 2025 Annual Report incl. Form 10-K (FY ended Jan 31, 2026) | 91 | 296 | [PDF](https://corporate.target.com/getmedia/79214b4b-6331-4b1c-b76f-acff121b40f9/2025-Annual-Report-Target-Corporation.pdf) |
| Costco | 2025 Annual Report incl. Form 10-K (FY ended Aug 31, 2025) | 76 | 241 | [PDF](https://s201.q4cdn.com/287523651/files/doc_financials/2025/ar/COST-Annual-Report-2025.pdf) |

If a link breaks, find the filing on [SEC EDGAR full-text search](https://www.sec.gov/edgar/search/) or the company's investor relations site.

File names used in this project (company detection in `02_parse_chunk.sql` relies on them containing "walmart", "target" or "cost"):
- `Walmart 2026 Annual Report.pdf`
- `2025-Annual-Report-Target-Corporation.pdf`
- `COST-Annual-Report-2025.pdf`
