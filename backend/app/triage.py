import os
import uuid
import numpy as np
import requests
from typing import List, Optional, Tuple
from pydantic import BaseModel, Field
from app.schemas import (
    ComplaintInput,
    ComplaintRecord,
    Department,
    UrgencyLevel,
)
from app.db import init_db, load_all_complaints, save_complaint

OLLAMA_BASE_URL = os.getenv("OLLAMA_BASE_URL", "http://localhost:11434")
EMBED_MODEL_NAME = os.getenv("EMBED_MODEL", "nomic-embed-text:latest")
OLLAMA_MODEL = os.getenv("OLLAMA_MODEL", "llama3.2:latest")
DUPLICATE_THRESHOLD = 0.82
EMBED_DIM = 768  # Dimension for nomic-embed-text:latest


class _LLMClassification(BaseModel):
    category: Department
    urgency: UrgencyLevel
    short_summary: str = Field(
        ..., description="One-line formal summary for the Panchayat officer"
    )


class ComplaintTriageEngine:
    def __init__(self, duplicate_threshold: float = DUPLICATE_THRESHOLD):
        self.duplicate_threshold = duplicate_threshold
        init_db()
        self.complaints, self.embeddings = load_all_complaints()

    def _embed_text(self, text: str) -> np.ndarray:
        try:
            response = requests.post(
                f"{OLLAMA_BASE_URL}/api/embed",
                json={"model": EMBED_MODEL_NAME, "input": [text]},
                timeout=10,
            )
            response.raise_for_status()
            vec = np.array(response.json()["embeddings"][0], dtype=np.float32)
            norm = np.linalg.norm(vec)
            return vec / (norm if norm > 0 else 1e-10)
        except Exception as e:
            print(f"Ollama unreachable for embedding, using zero vector: {e}")
            return np.zeros(EMBED_DIM, dtype=np.float32)

    def _fallback_classify(self, raw_text: str) -> _LLMClassification:
        text = raw_text.lower()
        if any(w in text for w in ["wire", "power", "electric", "light", "pole", "transformer"]):
            category = Department.electricity
        elif any(w in text for w in ["water", "pipe", "pump", "tank", "leak", "tap"]):
            category = Department.water_supply
        elif any(w in text for w in ["road", "pothole", "bridge", "street"]):
            category = Department.roads_and_infrastructure
        elif any(w in text for w in ["crop", "pest", "seed", "fertilizer", "irrigation", "farm"]):
            category = Department.agriculture
        elif any(w in text for w in ["garbage", "waste", "sewage", "drain", "toilet", "mosquito", "clinic", "health"]):
            category = Department.health_and_sanitation
        else:
            category = Department.other

        if any(w in text for w in ["live wire", "hazard", "emergency", "accident", "urgent", "no water"]):
            urgency = UrgencyLevel.critical
        elif any(w in text for w in ["broken", "blocked", "overflow", "leak", "major"]):
            urgency = UrgencyLevel.high
        else:
            urgency = UrgencyLevel.medium

        summary = raw_text.strip().replace("\n", " ")
        if len(summary) > 120:
            summary = summary[:117] + "..."

        return _LLMClassification(
            category=category,
            urgency=urgency,
            short_summary=summary or "Citizen complaint submitted",
        )

    def _classify_with_ollama(self, raw_text: str) -> _LLMClassification:
        system_prompt = (
            "You are a Gram Panchayat complaint triage assistant. "
            "Classify the citizen's complaint into the exact category and urgency level, "
            "and write a clear one-line formal summary in English. "
            "Return valid JSON matching the schema.\n"
            "Category rules:\n"
            "- electricity: streetlights, power cuts, electric poles, live wires, transformers\n"
            "- water_supply: drinking water, water pipes, hand pumps, water tanks, leaks\n"
            "- roads_and_infrastructure: potholes, broken roads, bridges, road blockages\n"
            "- agriculture: crops, pests, seeds, fertilizers, irrigation, farming subsidies\n"
            "- health_and_sanitation: garbage, waste, sewage, drainage, toilets, mosquitoes, clinics\n"
            "- other: anything not covered above\n"
            "Urgency rules:\n"
            "- critical: immediate safety hazard, drinking water outage, fallen live wire\n"
            "- high: major road blockage, broken water pipe, crop emergency\n"
            "- medium: streetlight out, drainage overflow, delayed subsidy\n"
            "- low: minor maintenance or general inquiry"
        )

        try:
            response = requests.post(
                f"{OLLAMA_BASE_URL}/api/chat",
                json={
                    "model": OLLAMA_MODEL,
                    "messages": [
                        {"role": "system", "content": system_prompt},
                        {"role": "user", "content": f"Complaint: {raw_text}"},
                    ],
                    "format": _LLMClassification.model_json_schema(),
                    "options": {"temperature": 0},
                    "stream": False,
                    "keep_alive": "1h",
                },
                timeout=15,
            )
            response.raise_for_status()
            content = response.json()["message"]["content"]
            return _LLMClassification.model_validate_json(content)
        except Exception as e:
            print(f"Ollama unreachable for classification, using fallback: {e}")
            return self._fallback_classify(raw_text)

    def _find_duplicate(
        self, ward_number: int, new_vec: np.ndarray
    ) -> Tuple[bool, Optional[str]]:
        if np.linalg.norm(new_vec) == 0:
            return False, None

        best_score = -1.0
        best_id: Optional[str] = None

        for record, existing_vec in zip(self.complaints, self.embeddings):
            if record.ward_number != ward_number or record.status != "open":
                continue
            score = float(np.dot(existing_vec, new_vec))
            if score > best_score:
                best_score = score
                best_id = record.id

        if best_score >= self.duplicate_threshold and best_id is not None:
            return True, best_id
        return False, None

    def process_complaint(self, payload: ComplaintInput) -> ComplaintRecord:
        vec = self._embed_text(payload.raw_text)
        is_dup, dup_id = self._find_duplicate(payload.ward_number, vec)
        classification = self._classify_with_ollama(payload.raw_text)

        record = ComplaintRecord(
            id=f"CMP-{uuid.uuid4().hex[:6].upper()}",
            citizen_name=payload.citizen_name,
            ward_number=payload.ward_number,
            raw_text=payload.raw_text,
            category=classification.category,
            urgency=classification.urgency,
            short_summary=classification.short_summary,
            is_duplicate=is_dup,
            duplicate_of_id=dup_id,
        )

        save_complaint(record, vec)
        self.complaints.insert(0, record)
        self.embeddings.insert(0, vec)
        return record
