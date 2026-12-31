import random
import re
import uuid
from datetime import datetime, timedelta
from typing import List, Optional, Dict, Any, Tuple
import requests
from fastapi import BackgroundTasks, Depends, FastAPI, Header, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel, Field
from app.auth import create_access_token, decode_access_token, hash_password, verify_password
from app.schemas import (
    SchemeQuery,
    SchemeAnswer,
    ComplaintInput,
    ComplaintRecord,
)
from app.rag_engine import CustomRAGEngine
from app.triage import ComplaintTriageEngine
from app.notifications import notify_citizen_complaint_update
from app.db import (
    init_db,
    save_otp,
    verify_and_consume_otp,
    create_user,
    get_user_by_email,
    get_user_by_phone,
    get_user_by_id,
    list_users,
    set_user_access,
    update_complaint_status,
    save_scheme_and_notify,
    update_scheme,
    delete_scheme,
    create_complaint_notification,
    get_notifications,
    get_all_schemes,
)

app = FastAPI(title="Digital E-Gram Panchayat API", version="0.6.0")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

rag = CustomRAGEngine()
triage = ComplaintTriageEngine()

EMAIL_REGEX = re.compile(r"^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$")
PHONE_REGEX = re.compile(r"^[6-9]\d{9}$")


# ---------------- PYDANTIC MODELS ----------------

class SendOtpInput(BaseModel):
    channel: str  # "email" or "phone"
    email: Optional[str] = None
    phone: Optional[str] = None


class SignupInput(BaseModel):
    name: str = Field(..., min_length=2)
    email: str = Field(..., min_length=5)
    phone: str = Field(..., min_length=10, max_length=10)
    password: str = Field(..., min_length=6)
    ward_number: int = 1
    target_group: str = "all"
    otp_channel: str  # "email" or "phone"
    otp_code: str = Field(..., min_length=6, max_length=6)


class LoginInput(BaseModel):
    email: str
    password: str


class UserAccessUpdate(BaseModel):
    is_active: bool


class StatusUpdate(BaseModel):
    status: str  # "open", "in_progress", "resolved"
    official_response: Optional[str] = None


class SchemePublishInput(BaseModel):
    title: str
    target_group: str = "All"
    summary: str
    deadline: Optional[str] = None


# ---------------- AUTH & NOTIFICATION HELPERS ----------------

def _public_user(user: Dict[str, Any]) -> Dict[str, Any]:
    return {
        "id": user["id"],
        "name": user["name"],
        "email": user["email"],
        "phone": user.get("phone"),
        "role": user["role"],
        "ward_number": user["ward_number"],
        "target_group": user["target_group"],
        "is_active": bool(user["is_active"]),
        "created_at": user["created_at"],
    }


def _find_citizen_contact(citizen_name: str, ward_number: int) -> Tuple[Optional[str], Optional[str]]:
    target = citizen_name.strip().lower()
    fallback_match: Tuple[Optional[str], Optional[str]] = (None, None)
    for u in list_users():
        if u.get("name", "").strip().lower() == target:
            if u.get("ward_number") == ward_number:
                return u.get("email"), u.get("phone")
            fallback_match = (u.get("email"), u.get("phone"))
    return fallback_match


def get_current_user(authorization: Optional[str] = Header(default=None)) -> Dict[str, Any]:
    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(status_code=401, detail="Missing or invalid Authorization header")
    token = authorization.split(" ", 1)[1].strip()
    payload = decode_access_token(token)
    if not payload:
        raise HTTPException(status_code=401, detail="Invalid or expired token")
    user = get_user_by_id(payload.get("sub", ""))
    if not user:
        raise HTTPException(status_code=401, detail="User not found")
    if not user["is_active"]:
        raise HTTPException(status_code=403, detail="Account has been disabled by admin")
    return user


def require_admin(user: Dict[str, Any] = Depends(get_current_user)) -> Dict[str, Any]:
    if user["role"] != "admin":
        raise HTTPException(status_code=403, detail="Admin privileges required")
    return user


# ---------------- STARTUP & HEALTH ----------------

@app.on_event("startup")
def startup_index():
    init_db()
    try:
        count = rag.index_directory("data/schemes")
        print(f"Indexed {count} scheme chunks from data/schemes")
    except requests.RequestException as exc:
        print(f"Ollama unreachable, scheme indexing deferred: {exc}")


@app.get("/health")
def health_check():
    return {
        "status": "ok",
        "indexed_chunks": len(rag.chunks),
        "total_complaints": len(triage.complaints),
    }


# ---------------- AUTH & OTP ROUTES ----------------

@app.post("/auth/send-otp")
def send_otp(payload: SendOtpInput):
    channel = payload.channel.strip().lower()
    if channel not in ("email", "phone"):
        raise HTTPException(status_code=400, detail="OTP channel must be 'email' or 'phone'")

    if channel == "email":
        dest = (payload.email or "").strip().lower()
        if not EMAIL_REGEX.match(dest):
            raise HTTPException(status_code=400, detail="Please enter a valid email address")
        if get_user_by_email(dest):
            raise HTTPException(status_code=400, detail="An account with this email already exists")
    else:
        dest = (payload.phone or "").strip()
        if not PHONE_REGEX.match(dest):
            raise HTTPException(
                status_code=400,
                detail="Please enter a valid 10-digit mobile number starting with 6–9",
            )
        if get_user_by_phone(dest):
            raise HTTPException(
                status_code=400,
                detail="An account with this mobile number already exists",
            )

    code = f"{random.randint(100000, 999999)}"
    expires_at = (datetime.utcnow() + timedelta(minutes=5)).isoformat()
    save_otp(dest, channel, code, expires_at)

    # Log OTP to backend terminal for local testing (replace with SMTP / SMS gateway in prod)
    print(f"[OTP] Channel={channel.upper()} Destination={dest} Code={code} (expires in 5m)")

    return {
        "sent": True,
        "channel": channel,
        "destination": dest,
        "message": f"OTP sent to your {channel}. Valid for 5 minutes.",
        "dev_otp": code,
    }


@app.post("/auth/signup")
def signup(payload: SignupInput):
    name = payload.name.strip()
    email = payload.email.strip().lower()
    phone = payload.phone.strip()
    channel = payload.otp_channel.strip().lower()

    if not EMAIL_REGEX.match(email):
        raise HTTPException(status_code=400, detail="Invalid email address format")
    if not PHONE_REGEX.match(phone):
        raise HTTPException(
            status_code=400,
            detail="Invalid mobile number format (must be 10 digits starting with 6–9)",
        )
    if channel not in ("email", "phone"):
        raise HTTPException(status_code=400, detail="OTP channel must be 'email' or 'phone'")

    if get_user_by_email(email):
        raise HTTPException(status_code=400, detail="An account with this email already exists")
    if get_user_by_phone(phone):
        raise HTTPException(
            status_code=400,
            detail="An account with this mobile number already exists",
        )

    destination = email if channel == "email" else phone
    if not verify_and_consume_otp(destination, channel, payload.otp_code):
        raise HTTPException(
            status_code=400,
            detail="Invalid or expired OTP. Please request a new OTP and try again.",
        )

    user_id = f"USR-{uuid.uuid4().hex[:6].upper()}"
    create_user(
        user_id=user_id,
        name=name,
        email=email,
        phone=phone,
        password_hash=hash_password(payload.password),
        role="citizen",
        ward_number=payload.ward_number,
        target_group=payload.target_group,
    )
    user = get_user_by_id(user_id)
    token = create_access_token(user_id, email, "citizen", name)
    return {"access_token": token, "token_type": "bearer", "user": _public_user(user)}


@app.post("/auth/login")
def login(payload: LoginInput):
    user = get_user_by_email(payload.email)
    if not user or not verify_password(payload.password, user["password_hash"]):
        raise HTTPException(status_code=401, detail="Invalid email or password")
    if not user["is_active"]:
        raise HTTPException(
            status_code=403,
            detail="Your account has been restricted by the Gram Panchayat Admin",
        )
    token = create_access_token(user["id"], user["email"], user["role"], user["name"])
    return {"access_token": token, "token_type": "bearer", "user": _public_user(user)}


@app.get("/auth/me")
def get_me(user: Dict[str, Any] = Depends(get_current_user)):
    return _public_user(user)


# ---------------- ADMIN: USER ACCESS CONTROL ----------------

@app.get("/admin/users")
def admin_list_users(_: Dict[str, Any] = Depends(require_admin)):
    return list_users()


@app.patch("/admin/users/{user_id}/access")
def admin_toggle_user_access(
    user_id: str,
    payload: UserAccessUpdate,
    admin: Dict[str, Any] = Depends(require_admin),
):
    if user_id == admin["id"] and not payload.is_active:
        raise HTTPException(status_code=400, detail="Admin cannot disable their own account")
    updated = set_user_access(user_id, payload.is_active)
    if not updated:
        raise HTTPException(status_code=404, detail="User not found")
    return {"user_id": user_id, "is_active": payload.is_active, "updated": True}


# ---------------- RAG / AI ----------------

@app.post("/rag/ask", response_model=SchemeAnswer)
def ask_scheme(payload: SchemeQuery):
    result = rag.answer_question(payload.question, top_k=payload.top_k)
    return SchemeAnswer(**result)


# ---------------- COMPLAINTS ----------------

@app.post("/complaints/submit", response_model=ComplaintRecord)
def submit_complaint(payload: ComplaintInput, background_tasks: BackgroundTasks):
    record = triage.process_complaint(payload)
    to_email, to_phone = _find_citizen_contact(record.citizen_name, record.ward_number)
    background_tasks.add_task(
        notify_citizen_complaint_update,
        to_email=to_email,
        to_phone=to_phone,
        citizen_name=record.citizen_name,
        complaint_id=record.id,
        status=record.status,
        category=str(record.category),
        summary=record.short_summary,
    )
    return record


@app.get("/complaints", response_model=List[ComplaintRecord])
def list_complaints():
    return triage.complaints


@app.patch("/complaints/{complaint_id}/respond")
def respond_to_complaint(
    complaint_id: str,
    payload: StatusUpdate,
    background_tasks: BackgroundTasks,
    _: Dict[str, Any] = Depends(require_admin),
):
    updated = update_complaint_status(
        complaint_id, payload.status, payload.official_response
    )
    if not updated:
        raise HTTPException(status_code=404, detail="Complaint not found")

    target_complaint = None
    for c in triage.complaints:
        if c.id == complaint_id:
            c.status = payload.status
            target_complaint = c
            break

    if target_complaint is not None:
        create_complaint_notification(
            notif_id=f"NTF-{uuid.uuid4().hex[:6].upper()}",
            ward_number=target_complaint.ward_number,
            complaint_id=complaint_id,
            status=payload.status,
            official_response=payload.official_response,
            created_at=datetime.utcnow().isoformat(),
        )
        to_email, to_phone = _find_citizen_contact(
            target_complaint.citizen_name, target_complaint.ward_number
        )
        background_tasks.add_task(
            notify_citizen_complaint_update,
            to_email=to_email,
            to_phone=to_phone,
            citizen_name=target_complaint.citizen_name,
            complaint_id=complaint_id,
            status=payload.status,
            category=str(target_complaint.category),
            summary=target_complaint.short_summary,
            official_response=payload.official_response,
        )

    return {"id": complaint_id, "status": payload.status, "updated": True}


# ---------------- SCHEMES CRUD ----------------

@app.post("/schemes/publish")
def publish_scheme(
    payload: SchemePublishInput,
    _: Dict[str, Any] = Depends(require_admin),
):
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


@app.put("/schemes/{scheme_id}")
def edit_scheme(
    scheme_id: str,
    payload: SchemePublishInput,
    _: Dict[str, Any] = Depends(require_admin),
):
    updated = update_scheme(
        scheme_id=scheme_id,
        title=payload.title,
        target_group=payload.target_group,
        summary=payload.summary,
        deadline=payload.deadline,
    )
    if not updated:
        raise HTTPException(status_code=404, detail="Scheme not found")
    return {"scheme_id": scheme_id, "status": "updated"}


@app.delete("/schemes/{scheme_id}")
def remove_scheme(
    scheme_id: str,
    _: Dict[str, Any] = Depends(require_admin),
):
    deleted = delete_scheme(scheme_id)
    if not deleted:
        raise HTTPException(status_code=404, detail="Scheme not found")
    return {"scheme_id": scheme_id, "status": "deleted"}


@app.get("/schemes")
def list_schemes():
    return get_all_schemes()


@app.get("/notifications")
def list_notifications(
    ward_number: Optional[int] = None, target_group: Optional[str] = None
):
    return get_notifications(ward_number=ward_number, target_group=target_group)
