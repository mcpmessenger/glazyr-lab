#!/usr/bin/env python3
"""Hermes session_model_usage helper for the heavy-page bench.

Usage:
  hermes_usage.py snapshot <state.db> <out.json>   - save current session_ids
  hermes_usage.py dump <state.db> <snapshot.json>  - print usage rows for
      sessions NOT in the snapshot, aggregated, as JSON on stdout.
"""
import json
import sqlite3
import sys


def session_ids(db):
    c = sqlite3.connect(db)
    try:
        return [r[0] for r in c.execute("SELECT session_id FROM session_model_usage")]
    finally:
        c.close()


def main():
    mode, db = sys.argv[1], sys.argv[2]
    if mode == "snapshot":
        ids = session_ids(db)
        with open(sys.argv[3], "w") as f:
            json.dump(ids, f)
        print(f"snapshot: {len(ids)} existing usage rows")
        return 0
    if mode == "dump":
        with open(sys.argv[3]) as f:
            old = set(json.load(f))
        c = sqlite3.connect(db)
        c.row_factory = sqlite3.Row
        rows = [dict(r) for r in c.execute(
            "SELECT * FROM session_model_usage ORDER BY first_seen")]
        c.close()
        new = [r for r in rows if r["session_id"] not in old]
        agg = {
            "rows": new,
            "sessions": len({r["session_id"] for r in new}),
            "api_call_count": sum(r["api_call_count"] for r in new),
            "input": sum(r["input_tokens"] for r in new),
            "output": sum(r["output_tokens"] for r in new),
            "cache_read": sum(r["cache_read_tokens"] for r in new),
            "cache_write": sum(r["cache_write_tokens"] for r in new),
            "reasoning": sum(r["reasoning_tokens"] for r in new),
            "total": sum(r["input_tokens"] + r["output_tokens"] +
                         r["cache_read_tokens"] + r["cache_write_tokens"]
                         for r in new),
            "estimated_cost_usd": sum(r["estimated_cost_usd"] for r in new),
            "actual_cost_usd": sum(r["actual_cost_usd"] for r in new),
        }
        print(json.dumps(agg, indent=1))
        return 0
    print("unknown mode", file=sys.stderr)
    return 2


if __name__ == "__main__":
    raise SystemExit(main())
