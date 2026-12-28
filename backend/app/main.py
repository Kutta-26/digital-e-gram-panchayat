import uuid
from datetime import datetime
from typing import List, Optional
from fastapi import FastAPI, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel
from app.schemas import (
    SchemeQuery,
    SchemeAnswer,
    ComplaintInput,
    ComplaintRecord,
)
from app.rag_engine import CustomRAGEngine
from app.triage import ComplaintTriageEngine
from app.db import (
    update_complaint_status,
    save_scheme_and_notify,
    create_complaint_notification,
    get_notifications,
    get_all_schemes,
)

app = FastAPI(title="Digital E-Gram Panchayat API", version="0.4.0")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

rag = CustomRAGEngine()
triage = ComplaintTriageEngine()


class StatusUpdate(BaseModel):
    status: str  # "open", "in_progress", "resolved"
    official_response: Optional[str] = None


class SchemePublishInput(BaseModel):
    title: str
    target_group: str = "farmers"  # e.g., "farmers", "women", "all"
    summary: str
    deadline: Optional[str] = None


@app.on_event("startup")
def startup_index():
    count = rag.index_directory("data/schemes")
    print(f"Indexed {count} scheme chunks from data/schemes")


@app.get("/health")
def health_check():
    return {
        "status": "ok",
        "indexed_chunks": len(rag.chunks),
        "total_complaints": len(triage.complaints),
    }


@app.post("/rag/ask", response_model=SchemeAnswer)
def ask_scheme(payload: SchemeQuery):
    result = rag.answer_question(payload.question, top_k=payload.top_k)
    return SchemeAnswer(**result)


@app.post("/complaints/submit", response_model=ComplaintRecord)
def submit_complaint(payload: ComplaintInput):
    return triage.process_complaint(payload)


@app.get("/complaints", response_model=List[ComplaintRecord])
def list_complaints():
    return triage.complaints


@app.patch("/complaints/{complaint_id}/respond")
def respond_to_complaint(complaint_id: str, payload: StatusUpdate):
    updated = update_complaint_status(
        complaint_id, payload.status, payload.official_response
    )
    if not updated:
        raise HTTPException(status_code=404, detail="Complaint not found")

    ward = None
    for c in triage.complaints:
        if c.id == complaint_id:
            c.status = payload.status
            ward = c.ward_number
            break

    if ward is not None:
        create_complaint_notification(
            notif_id=f"NTF-{uuid.uuid4().hex[:6].upper()}",
            ward_number=ward,
            complaint_id=complaint_id,
            status=payload.status,
            official_response=payload.official_response,
            created_at=datetime.utcnow().isoformat(),
        )

    return {"id": complaint_id, "status": payload.status, "updated": True}


@app.post("/schemes/publish")
def publish_scheme(payload: SchemePublishInput):
    scheme_id = f"SCH-{uuid.uuid4().hex[:6].upper()}"
    notif_id = f"NTF-{uuid.uuid4().hex[:6].upper()}"
    now = datetime.utcnow().isoformat()
    save_scheme_and_notify(
        scheme_id=scheme_id,
        title=payload.title,
        target_group=payload.target_group,
        summary=payload.summary,
        deadline=payload.deadline,
        notif_id=notif_id,
        created_at=now,
    )
    return {"scheme_id": scheme_id, "notification_id": notif_id, "status": "published"}


@app.get("/schemes")
def list_schemes():
    return get_all_schemes()


@app.get("/notifications")
def list_notifications(
    ward_number: Optional[int] = None, target_group: Optional[str] = None
):
    return get_notifications(ward_number=ward_number, target_group=target_group)
