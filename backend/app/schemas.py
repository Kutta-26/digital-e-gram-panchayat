from datetime import datetime
from enum import Enum
from typing import List, Optional
from pydantic import BaseModel, Field

class Department(str, Enum):
    WATER = "water_supply"
    ROADS = "roads_and_infrastructure"
    AGRICULTURE = "agriculture"
    ELECTRICITY = "electricity"
    HEALTH = "health_and_sanitation"
    OTHER = "other"

class UrgencyLevel(str, Enum):
    LOW = "low"
    MEDIUM = "medium"
    HIGH = "high"
    CRITICAL = "critical"

class ComplaintInput(BaseModel):
    citizen_name: str
    ward_number: int = Field(..., ge=1)
    language: str = "en"
    raw_text: str = Field(..., min_length=5)

class TriageResult(BaseModel):
    category: Department
    urgency: UrgencyLevel
    short_summary: str = Field(..., description="One-line formal summary for the Panchayat officer")
    is_duplicate: bool = False
    duplicate_of_id: Optional[str] = None

class ComplaintRecord(TriageResult):
    id: str
    citizen_name: str
    ward_number: int
    raw_text: str
    status: str = "open"
    created_at: datetime = Field(default_factory=datetime.utcnow)

class SchemeQuery(BaseModel):
    question: str = Field(..., min_length=3)
    top_k: int = Field(default=3, ge=1, le=5)

class RAGSource(BaseModel):
    scheme_name: str
    page_number: int
    score: float
    excerpt: str

class SchemeAnswer(BaseModel):
    answer: str
    sources: List[RAGSource]
    grounded: bool
    