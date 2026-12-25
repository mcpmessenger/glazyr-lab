#!/usr/bin/env python3
"""Glazyr 0.4 acceptance battery (bars frozen before the run, Dec 21, 2026).
Red cells x3: Codex C (gate <=114,795), Kilo C (<=128,460), Pi A (<=28,777).
Guards x1: Codex B, Kilo B (<=68,353), Pi C (<=69,967), Codex A, CC A (calls).
Runners/parsers replicate fixtures.py + fixtures3.py exactly.
"""
import json, os, re, subprocess, time, urllib.request

LAB = os.environ.get("GLAZYR_LAB_DIR") or os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CELL = os.path.join(LAB, "runs-v4-verify")
_NPM = os.path.join(os.environ.get("APPDATA", ""), "npm")
CODEX = os.path.join(_NPM, "codex.cmd")
CLAUDE = os.path.join(_NPM, "claude.cmd")
KILO = os.path.join(_NPM, "kilo.cmd")
PI = os.path.join(_NPM, "pi.cmd")
MODEL = "openrouter/anthropic/claude-sonnet-5"
KEY = os.environ["OPENROUTER_API_KEY"]
START = [None]
BUDGET_REL = 2.00

def or_usage():
    req = urllib.request.Request("https://openrouter.ai/api/v1/key",
                                 headers={"Authorization": "Bearer " + KEY})
    with urllib.request.urlopen(req, timeout=30) as r:
        return json.load(r)["data"].get("usage") or 0.0

def fetch(url):
    req = urllib.request.Request(url, headers={"User-Agent": "glazyr-lab/1.0"})
    with urllib.request.urlopen(req, timeout=40) as r:
        return r.read().decode("utf-8", "replace")

def gt_task(task):
    if task == "A":
        def get(u):
            with urllib.request.urlopen(u, timeout=30) as r:
                return json.load(r)
        top = get("https://hacker-news.firebaseio.com/v0/topstories.json")[0]
        item = get(f"https://hacker-news.firebaseio.com/v0/item/{top}.json")
        kids = item.get("kids", [])
        fc_text, fc_by = "", ""
        if kids:
            c = get(f"https://hacker-news.firebaseio.com/v0/item/{kids[0]}.json")
            fc_text = re.sub(r"<[^>]+>", " ", c.get("text", "") or "")
            fc_by = c.get("by", "")
        return {"story_id": top, "title": item.get("title"),
                "score": item.get("score"), "first_comment_by": fc_by,
                "first_comment_text": fc_text[:400], "top_level_count": len(kids)}
    if task == "B":
        html = fetch("https://en.wikipedia.org/wiki/List_of_best-selling_video_games")
        return {"expected": [["Tetris", "520", "Various"],
                             ["Minecraft", "425", "Mojang"],
                             ["Grand Theft Auto V", "235", "Rockstar"]],
                "page_has_tetris_520": ("Tetris" in html and "520" in html)}
    if task == "C":
        html = fetch("https://developer.mozilla.org/en-US/docs/Web/JavaScript/Reference/Global_Objects/Array/at")
        return {"expected_syntax": "at(index)",
                "page_has_at_index": "at(index)" in html,
                "negative_index_note": "negative" in html.lower()}
    return {}

def over_budget():
    return or_usage() > START[0] + BUDGET_REL

def save(tag, summary, out):
    with open(os.path.join(CELL, tag + ".events.jsonl"), "w", encoding="utf-8") as f:
        f.write(out)
    with open(os.path.join(CELL, tag + ".summary.json"), "w", encoding="utf-8") as f:
        json.dump(summary, f, indent=1)

def task_text(task):
    return open(os.path.join(LAB, "tasks", f"task{task}-glazyr.txt"),
                encoding="utf-8").read().strip()

def run_codex(text, tag):
    home = os.path.join(LAB, "runs-v3-codex", "home-glazyr04")
    workdir = os.path.join(CELL, "work-codex")
    os.makedirs(workdir, exist_ok=True)
    env = dict(os.environ); env["OPENROUTER_API_KEY"] = KEY; env["CODEX_HOME"] = home
    before = or_usage(); t0 = time.time()
    try:
        proc = subprocess.run(
            [CODEX, "exec", "--json", "--skip-git-repo-check", "-C", workdir, text],
            cwd=workdir, env=env, stdin=subprocess.DEVNULL, capture_output=True,
            text=True, encoding="utf-8", errors="replace", timeout=900)
        exit_code, out = proc.returncode, proc.stdout
    except subprocess.TimeoutExpired as e:
        exit_code = -99
        out = (e.stdout or b"").decode("utf-8", "replace") if isinstance(e.stdout, bytes) else (e.stdout or "")
    wall = time.time() - t0; after = or_usage()
    usage = {"input_tokens": 0, "cached_input_tokens": 0,
             "output_tokens": 0, "reasoning_output_tokens": 0}
    mcp_calls = []; texts = []
    for line in out.splitlines():
        line = line.strip()
        if not line.startswith("{"):
            continue
        try:
            ev = json.loads(line)
        except ValueError:
            continue
        if ev.get("type") == "turn.completed":
            u = ev.get("usage") or {}
            for k in usage:
                usage[k] += u.get(k, 0) or 0
        if ev.get("type") == "item.completed":
            item = ev.get("item") or {}
            if item.get("type") == "mcp_tool_call":
                mcp_calls.append(f"{item.get('server')}.{item.get('tool')}:{item.get('status')}")
            elif item.get("type") == "agent_message" and item.get("text"):
                texts.append(item["text"])
    summary = {"tag": tag, "harness": "codex", "wall_s": round(wall, 1),
               "exit": exit_code, "steps": len(mcp_calls), "usage": usage,
               "total_tokens": usage["input_tokens"] + usage["output_tokens"],
               "mcp_calls": mcp_calls, "or_usage_delta": round(after - before, 6),
               "answer_tail": (texts[-1][-1500:] if texts else "")}
    save(tag, summary, out)
    print(tag, "tokens=", summary["total_tokens"], "steps=", summary["steps"], flush=True)
    return summary

def run_kilo(text, tag):
    armdir = os.path.join(LAB, "runs-v3-kilo", "arm-glazyr04")
    env = dict(os.environ); env["OPENROUTER_API_KEY"] = KEY
    before = or_usage(); t0 = time.time()
    try:
        proc = subprocess.run(
            [KILO, "run", "--format", "json", "--auto", "--dir", armdir,
             "-m", MODEL, "--title", tag, text],
            cwd=armdir, env=env, capture_output=True, text=True,
            encoding="utf-8", errors="replace", timeout=900)
        exit_code, out = proc.returncode, proc.stdout
    except subprocess.TimeoutExpired as e:
        exit_code = -99
        out = (e.stdout or b"").decode("utf-8", "replace") if isinstance(e.stdout, bytes) else (e.stdout or "")
    wall = time.time() - t0; after = or_usage()
    toks = {"input": 0, "output": 0, "reasoning": 0, "cache_read": 0, "cache_write": 0}
    steps = 0; texts = []; tools = []
    for line in out.splitlines():
        line = line.strip()
        if not line.startswith("{"):
            continue
        try:
            ev = json.loads(line)
        except ValueError:
            continue
        part = ev.get("part") or {}
        if ev.get("type") == "step_finish" or part.get("type") == "step-finish":
            steps += 1
            tk = part.get("tokens") or {}
            toks["input"] += tk.get("input", 0)
            toks["output"] += tk.get("output", 0)
            toks["reasoning"] += tk.get("reasoning", 0)
            cache = tk.get("cache") or {}
            toks["cache_read"] += cache.get("read", 0)
            toks["cache_write"] += cache.get("write", 0)
        if part.get("type") == "tool":
            tools.append(part.get("tool"))
        if part.get("type") == "text" and part.get("text"):
            texts.append(part["text"])
    summary = {"tag": tag, "harness": "kilo", "wall_s": round(wall, 1),
               "exit": exit_code, "steps": steps, "tokens": toks,
               "total_tokens": sum(toks.values()), "tool_calls": tools,
               "or_usage_delta": round(after - before, 6),
               "answer_tail": (texts[-1][-1500:] if texts else "")}
    save(tag, summary, out)
    print(tag, "tokens=", summary["total_tokens"], "steps=", steps, flush=True)
    return summary

def run_pi(text, tag):
    agentdir = os.path.join(LAB, "runs-v3-pi", "agent-glazyr04")
    workdir = os.path.join(LAB, "runs-v3-pi", "work-glazyr04")
    os.makedirs(workdir, exist_ok=True)
    env = dict(os.environ); env["OPENROUTER_API_KEY"] = KEY
    before = or_usage(); t0 = time.time()
    try:
        proc = subprocess.run(
            [PI, "-p", "--mode", "json", "--agent-dir", agentdir,
             "--session-dir", os.path.join(CELL, "sessions-fx4"),
             "--model", MODEL, "--no-context-files", text],
            cwd=workdir, env=env, capture_output=True, text=True,
            encoding="utf-8", errors="replace", timeout=900)
        exit_code, out = proc.returncode, proc.stdout
    except subprocess.TimeoutExpired as e:
        exit_code = -99
        out = (e.stdout or b"").decode("utf-8", "replace") if isinstance(e.stdout, bytes) else (e.stdout or "")
    wall = time.time() - t0; after = or_usage()
    toks = {"input": 0, "output": 0, "reasoning": 0, "cache_read": 0, "cache_write": 0}
    turns = 0; tools = []; texts = []
    for line in out.splitlines():
        line = line.strip()
        if not line.startswith("{"):
            continue
        try:
            ev = json.loads(line)
        except ValueError:
            continue
        et = ev.get("type")
        if et == "turn_end":
            turns += 1
        if et == "tool_execution_start":
            tools.append(ev.get("toolName"))
        if et == "message_end":
            msg = ev.get("message") or {}
            if msg.get("role") == "assistant":
                u = msg.get("usage") or {}
                toks["input"] += u.get("input", 0)
                toks["output"] += u.get("output", 0)
                toks["reasoning"] += u.get("reasoning", 0)
                toks["cache_read"] += u.get("cacheRead", 0)
                toks["cache_write"] += u.get("cacheWrite", 0)
                parts = [p.get("text", "") for p in msg.get("content") or []
                         if isinstance(p, dict) and p.get("type") == "text"]
                if parts:
                    texts.append("\n".join(parts))
    summary = {"tag": tag, "harness": "pi", "wall_s": round(wall, 1),
               "exit": exit_code, "steps": turns, "tokens": toks,
               "total_tokens": sum(toks.values()), "tool_calls": tools,
               "or_usage_delta": round(after - before, 6),
               "answer_tail": (texts[-1][-1500:] if texts else "")}
    save(tag, summary, out)
    print(tag, "tokens=", summary["total_tokens"], "turns=", turns, flush=True)
    return summary

def run_cc(text, tag):
    workdir = os.path.join(CELL, "work-cc")
    os.makedirs(workdir, exist_ok=True)
    cfg = os.path.join(LAB, "configs", "cc-mcp-glazyr04.json")
    t0 = time.time()
    try:
        proc = subprocess.run(
            [CLAUDE, "-p", "--output-format", "stream-json", "--verbose",
             "--mcp-config", cfg, "--strict-mcp-config",
             "--permission-mode", "bypassPermissions",
             "--model", "claude-sonnet-5", text],
            cwd=workdir, stdin=subprocess.DEVNULL, capture_output=True,
            text=True, encoding="utf-8", errors="replace", timeout=900)
        exit_code, out = proc.returncode, proc.stdout
    except subprocess.TimeoutExpired as e:
        exit_code = -99
        out = (e.stdout or b"").decode("utf-8", "replace") if isinstance(e.stdout, bytes) else (e.stdout or "")
    wall = time.time() - t0
    seen = {}; tools = []; final_text = ""; cost = None
    for line in out.splitlines():
        line = line.strip()
        if not line.startswith("{"):
            continue
        try:
            ev = json.loads(line)
        except ValueError:
            continue
        if ev.get("type") == "assistant":
            msg = ev.get("message") or {}
            if msg.get("id"):
                seen[msg["id"]] = msg.get("usage") or {}
            for p in msg.get("content") or []:
                if isinstance(p, dict) and p.get("type") == "tool_use":
                    tools.append(p.get("name"))
        if ev.get("type") == "result":
            cost = ev.get("total_cost_usd")
            if ev.get("result"):
                final_text = ev["result"]
    total = sum((u.get("input_tokens", 0) or 0) + (u.get("output_tokens", 0) or 0)
                + (u.get("cache_read_input_tokens", 0) or 0)
                + (u.get("cache_creation_input_tokens", 0) or 0)
                for u in seen.values())
    summary = {"tag": tag, "harness": "claude-code", "wall_s": round(wall, 1),
               "exit": exit_code, "steps": len(tools), "total_tokens": total,
               "tool_calls": tools, "cc_cost_usd": cost,
               "answer_tail": (final_text or "")[-1500:]}
    save(tag, summary, out)
    print(tag, "tokens=", total, "steps=", summary["steps"], "cc_cost=", cost, flush=True)
    return summary

def block(harness, runner, task, n, prefix):
    gt = gt_task(task)
    with open(os.path.join(CELL, f"gt-fx4-{prefix}-{task}.json"), "w",
              encoding="utf-8") as f:
        json.dump(gt, f, indent=1)
    print("GT", prefix, task, json.dumps(gt)[:120], flush=True)
    text = task_text(task)
    for i in range(1, n + 1):
        if over_budget():
            print("BUDGET_STOP", flush=True)
            return False
        runner(text, f"fx4-{task.lower()}-{prefix}{i}")
    return True

def main():
    os.makedirs(CELL, exist_ok=True)
    START[0] = or_usage()
    print("FX4_START or_usage=", START[0], flush=True)
    plan = [
        ("codex", run_codex, "C", 3, "codex"),
        ("kilo", run_kilo, "C", 3, "kilo"),
        ("pi", run_pi, "A", 3, "pi"),
        ("codex", run_codex, "B", 1, "codex"),
        ("kilo", run_kilo, "B", 1, "kilo"),
        ("pi", run_pi, "C", 1, "pi"),
        ("codex", run_codex, "A", 1, "codex"),
        ("cc", run_cc, "A", 1, "cc"),
    ]
    for harness, runner, task, n, prefix in plan:
        if not block(harness, runner, task, n, prefix):
            print("FX4_DONE or_usage=", or_usage(), flush=True)
            return
    print("FX4_DONE or_usage=", or_usage(), flush=True)

if __name__ == "__main__":
    main()
