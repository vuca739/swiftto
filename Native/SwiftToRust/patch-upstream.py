#!/usr/bin/env python3
"""Apply the minimal compile fix to the pinned Stremio enginefs checkout.

Upstream f585ab6 references EngineCacheConfig in enginefs/src/lib.rs but
does not import it when the librqbit-only feature set is used.
"""
from pathlib import Path

root = Path.home() / ".cargo" / "git" / "checkouts"
matches = [
    p for p in root.rglob("enginefs/src/lib.rs")
    if any(parent.name.startswith("stream-server-") for parent in p.parents)
]
if len(matches) != 1:
    raise SystemExit(f"Expected one stream-server enginefs checkout, found {len(matches)}")

path = matches[0]
source = path.read_text()
line = "use crate::backend::priorities::EngineCacheConfig;\n"
if line in source:
    print(f"Upstream enginefs patch already applied: {path}")
    raise SystemExit(0)

anchor = "use crate::backend::{\n"
if source.count(anchor) != 1:
    raise SystemExit("Upstream enginefs import anchor changed; refusing an unsafe patch")

path.write_text(source.replace(anchor, line + anchor, 1))
print(f"Applied EngineCacheConfig import fix: {path}")
