# Digital E-Gram Panchayat

An end-to-end, 100% local, open-source governance platform built for rural Gram Panchayats. Citizens can receive scheme alerts, ask grounded AI questions over government scheme PDFs, submit complaints with automatic AI triage and duplicate detection, and track ticket status in real time — all with zero paid APIs or cloud dependencies.

## Architecture

```text
Flutter Cross-Platform App (Web / Android / iOS / Desktop)
   ├── Alerts   (GET  /notifications)
   ├── Ask AI   (POST /rag/ask)
   ├── Complain (POST /complaints/submit)
   └── Track    (GET  /complaints)
            │
            ▼  HTTP + CORS
FastAPI Backend (Pydantic v2)
   ├── Custom RAG Engine (PyMuPDF + NumPy cosine similarity)
   ├── Complaint Triage Engine (category, urgency, summary, duplicate detection)
   ├── SQLite Persistence (complaints, schemes, notifications)
   └── Automated Eval Harness (eval.py)
            │
            ▼
Local Ollama Runtime
   ├── llama3.2:latest         (grounded answering & complaint triage)
   └── nomic-embed-text:latest (local vector embeddings)
