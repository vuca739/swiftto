#!/usr/bin/env python3
"""Apply the minimal compile fix to the pinned Stremio enginefs checkout.

The pinned enginefs source uses EngineCacheConfig through the backend priorities
module but omits the import in enginefs/src/lib.rs for the librqbit-only build.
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
if "EngineCacheConfig" in source.split("use crate::backend::{", 1)[0]:
    print(f"Upstream enginefs import already present: {path}")
    raise SystemExit(0)

anchor = "use crate::backend::{"
if source.count(anchor) != 1:
    raise SystemExit("Upstream enginefs backend import not found exactly once; refusing an unsafe patch")

path.write_text(source.replace(anchor, line + anchor, 1))
print(f"Applied EngineCacheConfig import fix: {path}")
