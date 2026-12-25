#!/usr/bin/env python3
"""Hermes session_model_usage + tool audit helper for the Glazyr 0.3.9 bench.

Usage:
  hermes_usage_039.py snapshot <state.db> <out.json>
  hermes_usage_039.py dump <state.db> <snapshot.json>
"""
import json
import sqlite3
import sys


def session_ids(db):
    c = sqlite3.connect(db)
    try:
        return [r[0] for r in c.execute("SELECT DISTINCT session_id FROM session_model_usage")]
    finally:
        c.close()


def extract_tools_for_sessions(c, sids):
    if not sids:
        return []
    placeholders = ",".join("?" for _ in sids)
    tools = []
    seen = set()
    rows = c.execute(
        f"SELECT tool_calls, role, tool_name FROM messages WHERE session_id IN ({placeholders}) ORDER BY id",
        tuple(sids),
    ).fetchall()
    for tool_calls_raw, role, tool_name in rows:
        if role == "tool" and tool_name:
            if tool_name not in seen:
                seen.add(tool_name)
                tools.append(tool_name)
        if tool_calls_raw:
            try:
                parsed = json.loads(tool_calls_raw)
            except Exception:
                continue
            if isinstance(parsed, list):
                for tc in parsed:
                    if not isinstance(tc, dict):
                        continue
                    fn = tc.get("function")
                    name = fn.get("name") if isinstance(fn, dict) else tc.get("name")
                    if name and name not in seen:
                        seen.add(name)
                        tools.append(name)
    return tools


def main():
    mode, db = sys.argv[1], sys.argv[2]
    if mode == "snapshot":
        ids = session_ids(db)
        with open(sys.argv[3], "w", encoding="utf-8") as f:
            json.dump(ids, f)
        print(f"snapshot: {len(ids)} existing session_ids")
        return 0
    if mode == "dump":
        with open(sys.argv[3], encoding="utf-8") as f:
            old = set(json.load(f))
        c = sqlite3.connect(db)
        c.row_factory = sqlite3.Row
        try:
            rows = [dict(r) for r in c.execute(
                "SELECT * FROM session_model_usage ORDER BY first_seen"
            )]
            new = [r for r in rows if r["session_id"] not in old]
            new_sids = sorted({r["session_id"] for r in new})
            models = sorted({r["model"] for r in new if r.get("model")})
            providers = sorted({r["billing_provider"] for r in new if r.get("billing_provider")})
            base_urls = sorted({r["billing_base_url"] for r in new if r.get("billing_base_url")})
            tools_used = extract_tools_for_sessions(c, new_sids)
            tool_call_msg_count = 0
            if new_sids:
                ph = ",".join("?" for _ in new_sids)
                tool_call_msg_count = c.execute(
                    f"SELECT COUNT(*) FROM messages WHERE session_id IN ({ph}) AND role = 'tool'",
                    tuple(new_sids),
                ).fetchone()[0]
        finally:
            c.close()

        agg = {
            "rows": new,
            "sessions": len(new_sids),
            "session_ids": new_sids,
            "models": models,
            "billing_providers": providers,
            "billing_base_urls": base_urls,
            "api_call_count": sum(r["api_call_count"] for r in new),
            "input": sum(r["input_tokens"] for r in new),
            "output": sum(r["output_tokens"] for r in new),
            "cache_read": sum(r["cache_read_tokens"] for r in new),
            "cache_write": sum(r["cache_write_tokens"] for r in new),
            "reasoning": sum(r["reasoning_tokens"] for r in new),
            "total": sum(
                r["input_tokens"] + r["output_tokens"] + r["cache_read_tokens"] + r["cache_write_tokens"]
                for r in new
            ),
            "estimated_cost_usd": sum(float(r["estimated_cost_usd"] or 0.0) for r in new),
            "actual_cost_usd": sum(float(r["actual_cost_usd"] or 0.0) for r in new),
            "tools_used": tools_used,
            "tool_result_count": tool_call_msg_count,
        }
        print(json.dumps(agg, indent=1))
        return 0
    print("unknown mode", file=sys.stderr)
    return 2


if __name__ == "__main__":
    raise SystemExit(main())
