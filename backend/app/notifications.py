import os
import smtplib
from email.message import EmailMessage
from typing import Optional
import requests

SMTP_EMAIL = os.getenv("SMTP_EMAIL", "")
SMTP_APP_PASSWORD = os.getenv("SMTP_APP_PASSWORD", "")

# Free WhatsApp via CallMeBot (optional)
CALLMEBOT_API_KEY = os.getenv("CALLMEBOT_API_KEY", "")
CALLMEBOT_PHONE = os.getenv("CALLMEBOT_PHONE", "")  # with country code, e.g. 919876543210

# Free SMS via Textbelt (1 free SMS/day with key="textbelt")
TEXTBELT_API_KEY = os.getenv("TEXTBELT_API_KEY", "textbelt")
ENABLE_TEXTBELT_SMS = os.getenv("ENABLE_TEXTBELT_SMS", "false").lower() == "true"


def send_email_notification(to_email: str, subject: str, body: str) -> None:
    if not to_email or not SMTP_EMAIL or not SMTP_APP_PASSWORD:
        print(f"[EMAIL SKIPPED] Missing SMTP credentials or recipient for: {subject}")
        return
    try:
        msg = EmailMessage()
        msg["Subject"] = subject
        msg["From"] = f"Digital E-Gram Panchayat <{SMTP_EMAIL}>"
        msg["To"] = to_email
        msg.set_content(body)

        with smtplib.SMTP("smtp.gmail.com", 587, timeout=15) as server:
            server.starttls()
            server.login(SMTP_EMAIL, SMTP_APP_PASSWORD)
            server.send_message(msg)
        print(f"[EMAIL SENT] To={to_email} Subject={subject}")
    except Exception as exc:
        print(f"[EMAIL ERROR] Failed to send to {to_email}: {exc}")


def send_whatsapp_callmebot(message: str, phone: Optional[str] = None) -> None:
    target_phone = phone or CALLMEBOT_PHONE
    if not CALLMEBOT_API_KEY or not target_phone:
        return
    try:
        resp = requests.get(
            "https://api.callmebot.com/whatsapp.php",
            params={
                "phone": target_phone,
                "text": message,
                "apikey": CALLMEBOT_API_KEY,
            },
            timeout=15,
        )
        print(f"[WHATSAPP] status={resp.status_code} body={resp.text[:120]}")
    except Exception as exc:
        print(f"[WHATSAPP ERROR] {exc}")


def send_sms_textbelt(phone_10_digits: str, message: str) -> None:
    if not ENABLE_TEXTBELT_SMS or not phone_10_digits:
        return
    try:
        number = phone_10_digits if phone_10_digits.startswith("+") else f"+91{phone_10_digits}"
        resp = requests.post(
            "https://textbelt.com/text",
            data={
                "phone": number,
                "message": message,
                "key": TEXTBELT_API_KEY,
            },
            timeout=15,
        )
        print(f"[SMS TEXTBELT] {resp.json()}")
    except Exception as exc:
        print(f"[SMS ERROR] {exc}")


def notify_citizen_complaint_update(
    *,
    to_email: Optional[str],
    to_phone: Optional[str],
    citizen_name: str,
    complaint_id: str,
    status: str,
    category: str = "",
    summary: str = "",
    official_response: Optional[str] = None,
) -> None:
    status_label = status.replace("_", " ").title()
    subject = f"E-Gram Panchayat Complaint {complaint_id} - {status_label}"

    lines = [
        f"Hello {citizen_name},",
        "",
        f"Your complaint ({complaint_id}) status is now: {status_label}.",
    ]
    if category:
        lines.append(f"Department: {category.replace('_', ' ').title()}")
    if summary:
        lines.append(f"Summary: {summary}")
    if official_response:
        lines.append(f"Officer Response: {official_response}")
    lines.extend(["", "Thank you,", "Digital E-Gram Panchayat"])
    body = "\n".join(lines)

    short_text = (
        f"E-Gram Panchayat: Complaint {complaint_id} is now {status_label}."
        + (f" Note: {official_response}" if official_response else "")
    )

    if to_email:
        send_email_notification(to_email, subject, body)

    if CALLMEBOT_API_KEY and CALLMEBOT_PHONE:
        send_whatsapp_callmebot(short_text)

    if to_phone and ENABLE_TEXTBELT_SMS:
        send_sms_textbelt(to_phone, short_text)
