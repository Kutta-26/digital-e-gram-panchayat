import time
from app.rag_engine import CustomRAGEngine
from app.triage import ComplaintTriageEngine

TRIAGE_CASES = [
    ("Water pipe burst near Ward 2 tank", "water_supply"),
    ("Streetlight not working on main road", "electricity"),
    ("Potholes damaging tractors on village road", "roads_and_infrastructure"),
    ("Pest attack ruining paddy crop in Ward 5", "agriculture"),
    ("Garbage overflowing near primary health centre", "health_and_sanitation"),
]

RAG_CASES = [
    ("How much annual support does PM-KISAN provide?", True),
    ("What is the subsidy for buying a Tesla electric car?", False),
]


def main():
    print("=== 1. Testing Complaint Triage Accuracy ===")
    triage = ComplaintTriageEngine()
    correct = 0
    for text, expected in TRIAGE_CASES:
        t0 = time.time()
        pred = triage._classify_with_ollama(text)
        dt = time.time() - t0
        ok = pred.category.value == expected
        correct += int(ok)
        print(f"[{'PASS' if ok else 'FAIL'}] {expected} -> {pred.category.value} ({pred.urgency.value}) [{dt:.1f}s]")
    print(f"Triage Accuracy: {correct}/{len(TRIAGE_CASES)} ({correct/len(TRIAGE_CASES)*100:.0f}%)\n")

    print("=== 2. Testing RAG Groundedness ===")
    rag = CustomRAGEngine()
    rag.index_directory("data/schemes")
    rag_ok = 0
    for question, expect_grounded in RAG_CASES:
        res = rag.answer_question(question, top_k=2)
        ok = res["grounded"] == expect_grounded
        rag_ok += int(ok)
        print(f"[{'PASS' if ok else 'FAIL'}] grounded={res['grounded']} (expected {expect_grounded}) | Q: {question}")
    print(f"RAG Groundedness Score: {rag_ok}/{len(RAG_CASES)} ({rag_ok/len(RAG_CASES)*100:.0f}%)")


if __name__ == "__main__":
    main()
