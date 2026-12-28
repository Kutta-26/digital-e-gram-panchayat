import json
import os
import sqlite3
from datetime import datetime
from typing import Dict, Any, List, Optional, Tuple
import numpy as np
from app.auth import hash_password
from app.schemas import ComplaintRecord

DB_PATH = os.getenv("EGRAM_DB_PATH", "data/egram.db")


def _get_conn() -> sqlite3.Connection:
    os.makedirs(os.path.dirname(DB_PATH), exist_ok=True)
    conn = sqlite3.connect(DB_PATH)
    conn.row_factory = sqlite3.Row
    return conn


def init_db() -> None:
    with _get_conn() as conn:
        conn.execute(
            """
            CREATE TABLE IF NOT EXISTS users (
                id TEXT PRIMARY KEY,
                name TEXT NOT NULL,
                email TEXT UNIQUE NOT NULL,
                phone TEXT,
                password_hash TEXT NOT NULL,
                role TEXT NOT NULL DEFAULT 'citizen',
                ward_number INTEGER DEFAULT 1,
                target_group TEXT DEFAULT 'all',
                is_active INTEGER NOT NULL DEFAULT 1,
                created_at TEXT NOT NULL
            )
            """
        )

        # Safe migration for existing databases created before the phone column
        cols = [
            row["name"] for row in conn.execute("PRAGMA table_info(users)").fetchall()
        ]
        if "phone" not in cols:
            conn.execute("ALTER TABLE users ADD COLUMN phone TEXT")

        conn.execute(
            """
            CREATE TABLE IF NOT EXISTS otp_verifications (
                destination TEXT NOT NULL,
                channel TEXT NOT NULL,
                code TEXT NOT NULL,
                expires_at TEXT NOT NULL,
                created_at TEXT NOT NULL,
                PRIMARY KEY (destination, channel)
            )
            """
        )
        conn.execute(
            """
            CREATE TABLE IF NOT EXISTS complaints (
                id TEXT PRIMARY KEY,
                citizen_name TEXT NOT NULL,
                ward_number INTEGER NOT NULL,
                raw_text TEXT NOT NULL,
                category TEXT NOT NULL,
                urgency TEXT NOT NULL,
                short_summary TEXT NOT NULL,
                is_duplicate INTEGER NOT NULL,
                duplicate_of_id TEXT,
                status TEXT NOT NULL DEFAULT 'open',
                official_response TEXT,
                embedding_json TEXT NOT NULL,
                created_at TEXT NOT NULL
            )
            """
        )
        conn.execute(
            """
            CREATE TABLE IF NOT EXISTS schemes (
                id TEXT PRIMARY KEY,
                title TEXT NOT NULL,
                target_group TEXT NOT NULL,
                summary TEXT NOT NULL,
                deadline TEXT,
                created_at TEXT NOT NULL
            )
            """
        )
        conn.execute(
            """
            CREATE TABLE IF NOT EXISTS notifications (
                id TEXT PRIMARY KEY,
                ward_number INTEGER,
                target_group TEXT,
                title TEXT NOT NULL,
                body TEXT NOT NULL,
                notif_type TEXT NOT NULL,
                reference_id TEXT,
                created_at TEXT NOT NULL
            )
            """
        )

        # Seed default admin account if none exists
        existing_admin = conn.execute(
            "SELECT id FROM users WHERE email = ?", ("admin@egram.in",)
        ).fetchone()
        if not existing_admin:
            conn.execute(
                """
                INSERT INTO users (
                    id, name, email, phone, password_hash, role,
                    ward_number, target_group, is_active, created_at
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                (
                    "USR-ADMIN1",
                    "Panchayat Officer",
                    "admin@egram.in",
                    "9000000000",
                    hash_password("admin123"),
                    "admin",
                    0,
                    "all",
                    1,
                    datetime.utcnow().isoformat(),
                ),
            )
        conn.commit()


# ---------------- OTP VERIFICATION ----------------

def save_otp(destination: str, channel: str, code: str, expires_at: str) -> None:
    init_db()
    with _get_conn() as conn:
        conn.execute(
            """
            INSERT INTO otp_verifications (destination, channel, code, expires_at, created_at)
            VALUES (?, ?, ?, ?, ?)
            ON CONFLICT(destination, channel) DO UPDATE SET
                code = excluded.code,
                expires_at = excluded.expires_at,
                created_at = excluded.created_at
            """,
            (
                destination.strip().lower(),
                channel.strip().lower(),
                code.strip(),
                expires_at,
                datetime.utcnow().isoformat(),
            ),
        )
        conn.commit()


def verify_and_consume_otp(destination: str, channel: str, code: str) -> bool:
    init_db()
    dest = destination.strip().lower()
    ch = channel.strip().lower()
    with _get_conn() as conn:
        row = conn.execute(
            """
            SELECT code, expires_at FROM otp_verifications
            WHERE destination = ? AND channel = ?
            """,
            (dest, ch),
        ).fetchone()
        if not row:
            return False
        if row["code"] != code.strip():
            return False
        if datetime.fromisoformat(row["expires_at"]) < datetime.utcnow():
            conn.execute(
                "DELETE FROM otp_verifications WHERE destination = ? AND channel = ?",
                (dest, ch),
            )
            conn.commit()
            return False
        conn.execute(
            "DELETE FROM otp_verifications WHERE destination = ? AND channel = ?",
            (dest, ch),
        )
        conn.commit()
        return True


# ---------------- USER AUTH & ACCESS CONTROL ----------------

def create_user(
    user_id: str,
    name: str,
    email: str,
    phone: str,
    password_hash: str,
    role: str = "citizen",
    ward_number: int = 1,
    target_group: str = "all",
) -> None:
    init_db()
    with _get_conn() as conn:
        conn.execute(
            """
            INSERT INTO users (
                id, name, email, phone, password_hash, role,
                ward_number, target_group, is_active, created_at
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """,
            (
                user_id,
                name.strip(),
                email.strip().lower(),
                phone.strip(),
                password_hash,
                role,
                ward_number,
                target_group,
                1,
                datetime.utcnow().isoformat(),
            ),
        )
        conn.commit()


def get_user_by_email(email: str) -> Optional[Dict[str, Any]]:
    init_db()
    with _get_conn() as conn:
        row = conn.execute(
            "SELECT * FROM users WHERE email = ?", (email.strip().lower(),)
        ).fetchone()
        return dict(row) if row else None


def get_user_by_phone(phone: str) -> Optional[Dict[str, Any]]:
    init_db()
    with _get_conn() as conn:
        row = conn.execute(
            "SELECT * FROM users WHERE phone = ?", (phone.strip(),)
        ).fetchone()
        return dict(row) if row else None


def get_user_by_id(user_id: str) -> Optional[Dict[str, Any]]:
    init_db()
    with _get_conn() as conn:
        row = conn.execute(
            "SELECT * FROM users WHERE id = ?", (user_id,)
        ).fetchone()
        return dict(row) if row else None


def list_users() -> List[Dict[str, Any]]:
    init_db()
    with _get_conn() as conn:
        rows = conn.execute(
            """
            SELECT id, name, email, phone, role, ward_number, target_group, is_active, created_at
            FROM users
            ORDER BY created_at DESC
            """
        ).fetchall()
        result = []
        for r in rows:
            item = dict(r)
            item["is_active"] = bool(item["is_active"])
            result.append(item)
        return result


def set_user_access(user_id: str, is_active: bool) -> bool:
    init_db()
    with _get_conn() as conn:
        cur = conn.execute(
            "UPDATE users SET is_active = ? WHERE id = ?",
            (int(is_active), user_id),
        )
        conn.commit()
        return cur.rowcount > 0


# ---------------- COMPLAINTS ----------------

def save_complaint(record: ComplaintRecord, embedding: np.ndarray) -> None:
    with _get_conn() as conn:
        conn.execute(
            """
            INSERT INTO complaints (
                id, citizen_name, ward_number, raw_text, category, urgency,
                short_summary, is_duplicate, duplicate_of_id, status,
                official_response, embedding_json, created_at
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """,
            (
                record.id,
                record.citizen_name,
                record.ward_number,
                record.raw_text,
                record.category.value,
                record.urgency.value,
                record.short_summary,
                int(record.is_duplicate),
                record.duplicate_of_id,
                record.status,
                None,
                json.dumps(embedding.tolist()),
                record.created_at.isoformat(),
            ),
        )
        conn.commit()


def load_all_complaints() -> Tuple[List[ComplaintRecord], List[np.ndarray]]:
    init_db()
    records: List[ComplaintRecord] = []
    vectors: List[np.ndarray] = []
    with _get_conn() as conn:
        rows = conn.execute(
            "SELECT * FROM complaints ORDER BY created_at DESC"
        ).fetchall()
        for row in rows:
            records.append(
                ComplaintRecord(
                    id=row["id"],
                    citizen_name=row["citizen_name"],
                    ward_number=row["ward_number"],
                    raw_text=row["raw_text"],
                    category=row["category"],
                    urgency=row["urgency"],
                    short_summary=row["short_summary"],
                    is_duplicate=bool(row["is_duplicate"]),
                    duplicate_of_id=row["duplicate_of_id"],
                    status=row["status"],
                    created_at=datetime.fromisoformat(row["created_at"]),
                )
            )
            vectors.append(
                np.array(json.loads(row["embedding_json"]), dtype=np.float32)
            )
    return records, vectors


def update_complaint_status(
    complaint_id: str, status: str, official_response: Optional[str] = None
) -> bool:
    with _get_conn() as conn:
        cur = conn.execute(
            """
            UPDATE complaints
            SET status = ?, official_response = COALESCE(?, official_response)
            WHERE id = ?
            """,
            (status, official_response, complaint_id),
        )
        conn.commit()
        return cur.rowcount > 0


# ---------------- SCHEMES & NOTIFICATIONS ----------------

def save_scheme_and_notify(
    scheme_id: str,
    title: str,
    target_group: str,
    summary: str,
    deadline: Optional[str],
    notif_id: str,
    created_at: str,
) -> None:
    with _get_conn() as conn:
        conn.execute(
            """
            INSERT INTO schemes (id, title, target_group, summary, deadline, created_at)
            VALUES (?, ?, ?, ?, ?, ?)
            """,
            (scheme_id, title, target_group, summary, deadline, created_at),
        )
        conn.execute(
            """
            INSERT INTO notifications (id, ward_number, target_group, title, body, notif_type, reference_id, created_at)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?)
            """,
            (
                notif_id,
                None,
                target_group,
                f"New Scheme: {title}",
                summary,
                "new_scheme",
                scheme_id,
                created_at,
            ),
        )
        conn.commit()


def update_scheme(
    scheme_id: str,
    title: str,
    target_group: str,
    summary: str,
    deadline: Optional[str],
) -> bool:
    with _get_conn() as conn:
        cur = conn.execute(
            """
            UPDATE schemes
            SET title = ?, target_group = ?, summary = ?, deadline = ?
            WHERE id = ?
            """,
            (title, target_group, summary, deadline, scheme_id),
        )
        if cur.rowcount > 0:
            conn.execute(
                """
                UPDATE notifications
                SET target_group = ?, title = ?, body = ?
                WHERE reference_id = ? AND notif_type = 'new_scheme'
                """,
                (target_group, f"New Scheme: {title}", summary, scheme_id),
            )
        conn.commit()
        return cur.rowcount > 0


def delete_scheme(scheme_id: str) -> bool:
    with _get_conn() as conn:
        cur = conn.execute("DELETE FROM schemes WHERE id = ?", (scheme_id,))
        conn.execute(
            "DELETE FROM notifications WHERE reference_id = ? AND notif_type = 'new_scheme'",
            (scheme_id,),
        )
        conn.commit()
        return cur.rowcount > 0


def create_complaint_notification(
    notif_id: str,
    ward_number: int,
    complaint_id: str,
    status: str,
    official_response: Optional[str],
    created_at: str,
) -> None:
    body = (
        f"Your complaint {complaint_id} is now '{status}'."
        + (f" Officer reply: {official_response}" if official_response else "")
    )
    with _get_conn() as conn:
        conn.execute(
            """
            INSERT INTO notifications (id, ward_number, target_group, title, body, notif_type, reference_id, created_at)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?)
            """,
            (
                notif_id,
                ward_number,
                "citizens",
                f"Complaint Update: {complaint_id}",
                body,
                "complaint_update",
                complaint_id,
                created_at,
            ),
        )
        conn.commit()


def get_notifications(
    ward_number: Optional[int] = None, target_group: Optional[str] = None
):
    with _get_conn() as conn:
        query = "SELECT * FROM notifications WHERE 1=1"
        params = []
        if ward_number is not None:
            query += " AND (ward_number IS NULL OR ward_number = ?)"
            params.append(ward_number)
        if target_group is not None:
            query += " AND (target_group IS NULL OR target_group = 'all' OR target_group = ?)"
            params.append(target_group)
        query += " ORDER BY created_at DESC LIMIT 50"
        rows = conn.execute(query, params).fetchall()
        return [dict(r) for r in rows]


def get_all_schemes():
    with _get_conn() as conn:
        rows = conn.execute(
            "SELECT * FROM schemes ORDER BY created_at DESC"
        ).fetchall()
        return [dict(r) for r in rows]
