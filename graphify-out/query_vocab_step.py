import json
import re
from pathlib import Path


data = json.loads(Path("graphify-out/graph.json").read_text(encoding="utf-8"))
vocab: set[str] = set()
for node in data["nodes"]:
    for candidate in re.findall(
        r"[^\W\d_]+",
        node.get("label", "") or "",
        re.UNICODE,
    ):
        parts = re.findall(
            r"[A-Z]+(?=[A-Z][a-z])|[A-Z]?[a-z]+|[A-Z]+",
            candidate,
        ) or [candidate]
        for part in parts:
            token = part.lower()
            if 3 <= len(token) <= 30:
                vocab.add(token)

Path("graphify-out/.vocab.txt").write_text(
    "\n".join(sorted(vocab)),
    encoding="utf-8",
)
print(f"vocab: {len(vocab)} tokens")
