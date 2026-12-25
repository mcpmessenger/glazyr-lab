#!/usr/bin/env python3
"""Fetch live ground-truth snapshots for Tasks A (HN), B (Wikipedia), and C (MDN)."""
import datetime as dt
import html
import json
import pathlib
import re
import sys
import urllib.request

UA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) GlazyrBenchGT/1.0"


def get_json(url, timeout=20):
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return json.loads(r.read().decode("utf-8"))


def get_text(url, timeout=20):
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return r.read().decode("utf-8", errors="replace")


def strip_html(s):
    if not s:
        return ""
    s = re.sub(r"<p>", "\n", s)
    s = re.sub(r"<br\s*/?>", "\n", s)
    s = re.sub(r"<[^>]+>", "", s)
    return html.unescape(s).strip()


def fetch_task_a(out_path):
    ids = get_json("https://hacker-news.firebaseio.com/v0/topstories.json")[:5]
    stories = []
    for sid in ids:
        item = get_json(f"https://hacker-news.firebaseio.com/v0/item/{sid}.json")
        if not item:
            continue
        first_comment = None
        for kid in item.get("kids") or []:
            c = get_json(f"https://hacker-news.firebaseio.com/v0/item/{kid}.json")
            if c and not c.get("deleted") and not c.get("dead") and c.get("type") == "comment":
                first_comment = {
                    "id": c.get("id"),
                    "by": c.get("by"),
                    "text_raw": c.get("text", ""),
                    "text_plain": strip_html(c.get("text", "")),
                }
                break
        stories.append({
            "id": item.get("id"),
            "title": item.get("title"),
            "score": item.get("score"),
            "url": item.get("url"),
            "descendants": item.get("descendants"),
            "first_comment": first_comment,
        })
    payload = {
        "task": "A",
        "captured_at": dt.datetime.now(dt.timezone.utc).isoformat(),
        "top_story": stories[0] if stories else None,
        "top_5": stories,
    }
    pathlib.Path(out_path).write_text(json.dumps(payload, indent=2, ensure_ascii=False), encoding="utf-8")
    print(f"GT-A saved: #{payload['top_story']['id']} '{payload['top_story']['title']}' ({payload['top_story']['score']} pts)")


def fetch_task_b(out_path):
    page_html = get_text("https://en.wikipedia.org/wiki/List_of_best-selling_video_games")
    # Extract wikitable rows (first wikitable)
    m = re.search(r'<table[^>]*class="[^"]*wikitable[^"]*"[^>]*>(.*?)</table>', page_html, re.S)
    rows_out = []
    if m:
        trs = re.findall(r"<tr[^>]*>(.*?)</tr>", m.group(1), re.S)
        for tr in trs[:6]:
            cells = re.findall(r"<t[hd][^>]*>(.*?)</t[hd]>", tr, re.S)
            rows_out.append([re.sub(r"\s+", " ", strip_html(c)).strip() for c in cells])
    payload = {
        "task": "B",
        "captured_at": dt.datetime.now(dt.timezone.utc).isoformat(),
        "url": "https://en.wikipedia.org/wiki/List_of_best-selling_video_games",
        "top_rows": rows_out,
    }
    pathlib.Path(out_path).write_text(json.dumps(payload, indent=2, ensure_ascii=False), encoding="utf-8")
    print(f"GT-B saved: {len(rows_out)} rows")
    for r in rows_out[:4]:
        print("  ", r)


def fetch_task_c(out_path):
    url = "https://developer.mozilla.org/en-US/docs/Web/JavaScript/Reference/Global_Objects/Array/at"
    page_html = get_text(url)
    syntax_m = re.search(r'id="syntax".*?<pre[^>]*>(.*?)</pre>', page_html, re.S | re.I)
    syntax_txt = strip_html(syntax_m.group(1)) if syntax_m else ""
    ret_m = re.search(r'id="return_value".*?</h\d>(.*?)(?:<h\d|<section)', page_html, re.S | re.I)
    ret_txt = re.sub(r"\s+", " ", strip_html(ret_m.group(1))).strip() if ret_m else ""
    desc_m = re.search(r'id="parameters".*?</h\d>(.*?)(?:<h\d|<section)', page_html, re.S | re.I)
    param_txt = re.sub(r"\s+", " ", strip_html(desc_m.group(1))).strip() if desc_m else ""
    payload = {
        "task": "C",
        "captured_at": dt.datetime.now(dt.timezone.utc).isoformat(),
        "url": url,
        "syntax": syntax_txt,
        "parameters": param_txt[:600],
        "return_value": ret_txt[:600],
    }
    pathlib.Path(out_path).write_text(json.dumps(payload, indent=2, ensure_ascii=False), encoding="utf-8")
    print(f"GT-C saved: syntax={syntax_txt!r}")


def main():
    task, out_path = sys.argv[1].upper(), sys.argv[2]
    pathlib.Path(out_path).parent.mkdir(parents=True, exist_ok=True)
    if task == "A":
        fetch_task_a(out_path)
    elif task == "B":
        fetch_task_b(out_path)
    elif task == "C":
        fetch_task_c(out_path)
    else:
        print(f"Unknown task: {task}", file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
