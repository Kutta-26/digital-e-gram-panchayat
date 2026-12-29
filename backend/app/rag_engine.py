import os
import pymupdf
import numpy as np
import requests
from typing import List, Dict, Any

OLLAMA_BASE_URL = os.getenv("OLLAMA_BASE_URL", "http://localhost:11434")
EMBED_MODEL_NAME = os.getenv("EMBED_MODEL", "nomic-embed-text:latest")
OLLAMA_MODEL = os.getenv("OLLAMA_MODEL", "llama3.2:latest")


class CustomRAGEngine:
    def __init__(self, chunk_size: int = 350, overlap: int = 50):
        self.chunk_size = chunk_size
        self.overlap = overlap
        self.chunks: List[Dict[str, Any]] = []
        self.embeddings: np.ndarray | None = None

    def _embed_texts(self, texts: List[str]) -> np.ndarray:
        response = requests.post(
            f"{OLLAMA_BASE_URL}/api/embed",
            json={"model": EMBED_MODEL_NAME, "input": texts},
            timeout=120,
        )
        response.raise_for_status()
        vectors = np.array(response.json()["embeddings"], dtype=np.float32)
        # L2-normalize so dot product == cosine similarity
        norms = np.linalg.norm(vectors, axis=1, keepdims=True)
        norms[norms == 0] = 1e-10
        return vectors / norms

    def extract_and_chunk_pdf(self, pdf_path: str) -> List[Dict[str, Any]]:
        doc = pymupdf.open(pdf_path)
        scheme_name = os.path.basename(pdf_path).replace(".pdf", "")
        extracted_chunks = []

        for page_index in range(len(doc)):
            text = doc[page_index].get_text("text").strip()
            if not text:
                continue
            words = text.split()
            step = max(1, self.chunk_size - self.overlap)
            for i in range(0, len(words), step):
                chunk_text = " ".join(words[i : i + self.chunk_size])
                if len(chunk_text) > 30:
                    extracted_chunks.append({
                        "scheme_name": scheme_name,
                        "page_number": page_index + 1,
                        "text": chunk_text,
                    })
        return extracted_chunks

    def index_directory(self, directory_path: str) -> int:
        all_chunks = []
        if not os.path.exists(directory_path):
            return 0
        for filename in os.listdir(directory_path):
            if filename.lower().endswith(".pdf"):
                full_path = os.path.join(directory_path, filename)
                all_chunks.extend(self.extract_and_chunk_pdf(full_path))

        self.chunks = all_chunks
        if self.chunks:
            texts = [c["text"] for c in self.chunks]
            self.embeddings = self._embed_texts(texts)
        return len(self.chunks)

    def retrieve(self, query: str, top_k: int = 3) -> List[Dict[str, Any]]:
        if not self.chunks:
            return []
        if self.embeddings is None:
            self.embeddings = self._embed_texts([c["text"] for c in self.chunks])
        q_vec = self._embed_texts([query])[0]
        scores = np.dot(self.embeddings, q_vec)
        top_indices = np.argsort(scores)[::-1][:top_k]

        results = []
        for idx in top_indices:
            chunk = self.chunks[idx]
            results.append({
                "scheme_name": chunk["scheme_name"],
                "page_number": chunk["page_number"],
                "score": round(float(scores[idx]), 4),
                "excerpt": chunk["text"],
            })
        return results

    def answer_question(self, question: str, top_k: int = 3) -> Dict[str, Any]:
        sources = self.retrieve(question, top_k=top_k)
        if not sources:
            return {
                "answer": "Not found in official scheme documents.",
                "sources": [],
                "grounded": False,
            }

        context_block = "\n\n".join(
            f"[{s['scheme_name']} | Page {s['page_number']}]\n{s['excerpt']}"
            for s in sources
        )
        prompt = (
            "You are a helpful E-Gram Panchayat assistant for rural citizens. "
            "Answer the question ONLY using the official scheme context below. "
            "If the answer is not in the context, reply exactly: 'Not found in official scheme documents.' "
            "Keep the language simple and cite the scheme name and page number.\n\n"
            f"CONTEXT:\n{context_block}\n\n"
            f"QUESTION: {question}\nANSWER:"
        )

        response = requests.post(
            f"{OLLAMA_BASE_URL}/api/generate",
            json={
                "model": OLLAMA_MODEL,
                "prompt": prompt,
                "stream": False,
                "keep_alive": "1h",
            },
            timeout=300,
        )

        response.raise_for_status()
        answer_text = response.json().get("response", "").strip()
        is_grounded = "not found in official scheme documents" not in answer_text.lower()

        return {
            "answer": answer_text,
            "sources": sources,
            "grounded": is_grounded,
        }
