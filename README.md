# Digital E-Gram Panchayat

An AI-powered, **100% free & locally runnable** backend for rural governance. It helps citizens stay updated on government agricultural schemes, raise complaints, and receive official Panchayat responses—powered by a custom **pure-Python RAG pipeline** (zero LangChain/LlamaIndex) and **structured LLM complaint triage**.

## Key Features
- **Custom Pure-Python RAG (`rag_engine.py`):** Extracts text from scheme PDFs with `PyMuPDF`, applies sliding-window chunking with page metadata, generates embeddings via local Ollama (`nomic-embed-text:latest`), and performs exact `numpy` cosine-similarity retrieval with strict citation grounding.
- **Automated Complaint Triage (`triage.py`):** Uses Ollama (`llama3.2:latest`) with Pydantic v2 JSON schema enforcement (`temperature=0`) to classify complaints by department, urgency, and one-line officer summary.
- **Ward-Level Duplicate Detection:** Flags duplicate complaints in the same ward using cosine similarity (`>= 0.82`) against open tickets stored in SQLite.
- **Scheme Alerts & Citizen Notifications (`db.py`, `main.py`):** Persists complaints, vector embeddings, published schemes, and targeted notifications (`ward_number`, `target_group`) in SQLite.
- **Built-in AI Evaluation (`eval.py`):** Benchmarks triage accuracy and RAG groundedness automatically.

## Tech Stack (100% Free & Local)
- **API & Validation:** FastAPI, Pydantic v2, Uvicorn
- **Database:** SQLite (`sqlite3`) with persisted embedding vectors
- **Document Parsing & Math:** PyMuPDF (`pymupdf`), NumPy
- **Local AI (Ollama):** `llama3.2:latest` (LLM), `nomic-embed-text:latest` (Embeddings)

## Evaluation Benchmarks (`python eval.py`)
After an initial prompt-engineering baseline revealed boundary ambiguity between `electricity`/`roads_and_infrastructure` and `health_and_sanitation`/`water_supply`, explicit category rules were added to `triage.py`:

| Metric | Baseline | After Prompt Iteration | Avg Latency |
| :--- | :---: | :---: | :---: |
| **Complaint Triage Accuracy** | 3/5 (60%) | **5/5 (100%)** | ~3.4s / ticket |
| **RAG Groundedness Score** | 2/2 (100%) | **2/2 (100%)** | Local |

## API Endpoints
| Method | Endpoint | Description |
| :--- | :--- | :--- |
| `GET` | `/health` | Service status, indexed chunks, and complaint count |
| `POST` | `/rag/ask` | Grounded Q&A over official scheme PDFs with page citations |
| `POST` | `/complaints/submit` | Auto-triages complaint and detects same-ward duplicates |
| `GET` | `/complaints` | Lists all persisted complaints |
| `PATCH` | `/complaints/{id}/respond` | Officer status update + citizen notification trigger |
| `POST` | `/schemes/publish` | Publishes a new scheme and creates a targeted notification |
| `GET` | `/schemes` | Lists published schemes |
| `GET` | `/notifications` | Filtered citizen feed (`?ward_number=&target_group=`) |

## Quick Start
```bash
# 1. Ensure Ollama has the local models
ollama pull llama3.2:latest
ollama pull nomic-embed-text:latest

# 2. Set up the backend
cd backend
python -m venv venv
venv\Scripts\activate  # Windows
pip install -r requirements.txt

# 3. Run the API server
fastapi dev app/main.py
# Open [http://127.0.0.1:8000/docs](http://127.0.0.1:8000/docs)

# 4. Run the AI evaluation suite
python eval.py
