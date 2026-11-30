#!/usr/bin/env python3
"""Concurrency-safe Shared Blackboard Coordinator for Pattern 06 (Agent Swarm).

Uses POSIX advisory file locking (fcntl.flock LOCK_EX / LOCK_SH) around an
append-only JSONL event log (`board.jsonl`) so multiple autonomous worker
processes can safely:
  1. Atomically claim and complete tasks (`pending -> claimed -> done`)
  2. Post typed peer-to-peer `@mention` messages (`contract`, `question`, `ack`, `done`)
  3. Block/wake reactively when matching contracts or upstream tasks complete
  4. Render the full task state board and chronological message timeline
"""

from __future__ import annotations

import argparse
import contextlib
import datetime as dt
import fcntl
import json
import os
import sys
import time
from pathlib import Path
from typing import Any, Iterator


VALID_MSG_TYPES = ("contract", "question", "ack", "done")


def utc_now_iso() -> str:
    return dt.datetime.now(dt.timezone.utc).strftime("%H:%M:%S.%f")[:-3] + "Z"


def resolve_board_path(cli_board: str | None) -> Path:
    raw = cli_board or os.environ.get("BLACKBOARD_FILE") or "board.jsonl"
    return Path(raw).resolve()


@contextlib.contextmanager
def locked_board(board_path: Path, exclusive: bool = True) -> Iterator[Path]:
    board_path.parent.mkdir(parents=True, exist_ok=True)
    lock_path = board_path.with_suffix(board_path.suffix + ".lock")
    with open(lock_path, "a+", encoding="utf-8") as lock_fh:
        mode = fcntl.LOCK_EX if exclusive else fcntl.LOCK_SH
        fcntl.flock(lock_fh.fileno(), mode)
        try:
            if not board_path.exists():
                board_path.touch()
            yield board_path
        finally:
            fcntl.flock(lock_fh.fileno(), fcntl.LOCK_UN)


def read_events_unlocked(board_path: Path) -> list[dict[str, Any]]:
    events: list[dict[str, Any]] = []
    if not board_path.exists():
        return events
    for line in board_path.read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if line:
            events.append(json.loads(line))
    return events


def append_event_unlocked(board_path: Path, payload: dict[str, Any]) -> dict[str, Any]:
    existing = read_events_unlocked(board_path)
    record = {
        "seq": len(existing) + 1,
        "ts": utc_now_iso(),
        **payload,
    }
    with open(board_path, "a", encoding="utf-8") as fh:
        fh.write(json.dumps(record, ensure_ascii=False) + "\n")
        fh.flush()
        os.fsync(fh.fileno())
    return record


def reconstruct_tasks(events: list[dict[str, Any]]) -> dict[str, dict[str, Any]]:
    tasks: dict[str, dict[str, Any]] = {}
    for ev in events:
        kind = ev.get("event")
        if kind == "task_added":
            tasks[ev["task_id"]] = {
                "id": ev["task_id"],
                "title": ev["title"],
                "status": "pending",
                "claimed_by": None,
                "summary": "",
                "updated_seq": ev["seq"],
            }
        elif kind == "task_claimed":
            tid = ev["task_id"]
            if tid in tasks:
                tasks[tid]["status"] = "claimed"
                tasks[tid]["claimed_by"] = ev["agent"]
                tasks[tid]["updated_seq"] = ev["seq"]
        elif kind == "task_completed":
            tid = ev["task_id"]
            if tid in tasks:
                tasks[tid]["status"] = "done"
                tasks[tid]["claimed_by"] = ev["agent"]
                tasks[tid]["summary"] = ev.get("summary", "")
                tasks[tid]["updated_seq"] = ev["seq"]
    return tasks


def normalize_targets(raw_to: str) -> list[str]:
    items: list[str] = []
    for token in raw_to.replace(",", " ").split():
        clean = token.strip()
        if not clean:
            continue
        if not clean.startswith("@"):
            clean = f"@{clean}"
        items.append(clean)
    return items or ["@all"]


def message_matches_recipient(msg_event: dict[str, Any], agent: str | None) -> bool:
    if not agent:
        return True
    tag = agent if agent.startswith("@") else f"@{agent}"
    targets = msg_event.get("to", [])
    return "@all" in targets or tag in targets or f"@{agent}" in msg_event.get("msg", "")


def cmd_init(args: argparse.Namespace) -> int:
    board = resolve_board_path(args.board)
    lock_path = board.with_suffix(board.suffix + ".lock")
    board.parent.mkdir(parents=True, exist_ok=True)
    if board.exists():
        board.unlink()
    if lock_path.exists():
        lock_path.unlink()
    with locked_board(board, exclusive=True):
        append_event_unlocked(
            board,
            {
                "event": "board_initialized",
                "goal": args.goal or "FEAT-AUDIT Swarm Collaboration",
            },
        )
    return 0


def cmd_add_task(args: argparse.Namespace) -> int:
    board = resolve_board_path(args.board)
    with locked_board(board, exclusive=True):
        events = read_events_unlocked(board)
        tasks = reconstruct_tasks(events)
        if args.id in tasks:
            print(f"Task {args.id} already exists", file=sys.stderr)
            return 1
        append_event_unlocked(
            board,
            {
                "event": "task_added",
                "task_id": args.id,
                "title": args.title,
            },
        )
    return 0


def cmd_claim_task(args: argparse.Namespace) -> int:
    board = resolve_board_path(args.board)
    with locked_board(board, exclusive=True):
        events = read_events_unlocked(board)
        tasks = reconstruct_tasks(events)
        if args.id not in tasks:
            print(f"Unknown task: {args.id}", file=sys.stderr)
            return 1
        cur = tasks[args.id]
        if cur["status"] != "pending":
            print(
                f"Atomic claim rejected: {args.id} is already '{cur['status']}' by {cur['claimed_by']}",
                file=sys.stderr,
            )
            return 2
        append_event_unlocked(
            board,
            {
                "event": "task_claimed",
                "task_id": args.id,
                "agent": args.agent,
            },
        )
    return 0


def cmd_complete_task(args: argparse.Namespace) -> int:
    board = resolve_board_path(args.board)
    with locked_board(board, exclusive=True):
        events = read_events_unlocked(board)
        tasks = reconstruct_tasks(events)
        if args.id not in tasks:
            print(f"Unknown task: {args.id}", file=sys.stderr)
            return 1
        cur = tasks[args.id]
        if cur["status"] == "done":
            return 0
        if cur["claimed_by"] not in (None, args.agent):
            print(
                f"Cannot complete {args.id}: owned by {cur['claimed_by']}, not {args.agent}",
                file=sys.stderr,
            )
            return 2
        append_event_unlocked(
            board,
            {
                "event": "task_completed",
                "task_id": args.id,
                "agent": args.agent,
                "summary": args.summary or "",
            },
        )
    return 0


def cmd_post(args: argparse.Namespace) -> int:
    board = resolve_board_path(args.board)
    extra_schema = json.loads(args.schema_json) if args.schema_json else None
    with locked_board(board, exclusive=True):
        payload: dict[str, Any] = {
            "event": "message",
            "from": args.sender,
            "to": normalize_targets(args.to),
            "msg_type": args.type,
            "msg": args.msg,
        }
        if extra_schema is not None:
            payload["schema"] = extra_schema
        append_event_unlocked(board, payload)
    return 0


def cmd_wait_message(args: argparse.Namespace) -> int:
    board = resolve_board_path(args.board)
    deadline = time.monotonic() + args.timeout
    while time.monotonic() < deadline:
        with locked_board(board, exclusive=False):
            events = read_events_unlocked(board)
        for ev in events:
            if ev.get("event") != "message":
                continue
            if args.type and ev.get("msg_type") != args.type:
                continue
            if args.sender and ev.get("from") != args.sender:
                continue
            if not message_matches_recipient(ev, args.recipient):
                continue
            print(json.dumps(ev, ensure_ascii=False))
            return 0
        time.sleep(0.05)
    print("Timeout waiting for matching blackboard message", file=sys.stderr)
    return 1


def cmd_wait_tasks(args: argparse.Namespace) -> int:
    board = resolve_board_path(args.board)
    wanted = [t.strip() for t in args.ids.split(",") if t.strip()]
    deadline = time.monotonic() + args.timeout
    while time.monotonic() < deadline:
        with locked_board(board, exclusive=False):
            tasks = reconstruct_tasks(read_events_unlocked(board))
        if wanted and all(tasks.get(tid, {}).get("status") == "done" for tid in wanted):
            return 0
        time.sleep(0.05)
    print(f"Timeout waiting for tasks to finish: {wanted}", file=sys.stderr)
    return 1


def cmd_render_board(args: argparse.Namespace) -> int:
    board = resolve_board_path(args.board)
    with locked_board(board, exclusive=False):
        events = read_events_unlocked(board)
    tasks = reconstruct_tasks(events)
    messages = [e for e in events if e.get("event") == "message"]

    print("=" * 104)
    print(f"📋 SHARED BLACKBOARD SNAPSHOT ({board.name} — {len(events)} atomic fcntl-locked events)")
    print("=" * 104)
    print("1️⃣  Task Claim Pool (Atomic State Machine: pending -> claimed -> done)")
    print("-" * 104)
    print(f"{'Task ID':<14} | {'Status':<10} | {'Owner Agent':<15} | {'Title / Completion Summary'}")
    print("-" * 104)
    for tid, info in tasks.items():
        status_icon = {
            "pending": "⏳ pending",
            "claimed": "🔨 claimed",
            "done": "✅ done",
        }.get(info["status"], info["status"])
        owner = info["claimed_by"] or "-"
        detail = info["title"]
        if info["summary"]:
            detail = f"{detail} -> [{info['summary']}]"
        print(f"{tid:<14} | {status_icon:<10} | {owner:<15} | {detail}")

    print("")
    print("2️⃣  Peer-to-Peer @mention Message Stream (Chronological Event Log)")
    print("-" * 104)
    for msg in messages:
        badge = f"[{msg['msg_type'].upper()}]"
        targets = " ".join(msg["to"])
        print(f"  #{msg['seq']:02d} {msg['ts']}  {badge:<11} {msg['from']} -> {targets}")
        print(f"      💬 {msg['msg']}")
        if "schema" in msg:
            compact_schema = json.dumps(msg["schema"], ensure_ascii=False)
            print(f"      📐 Schema: {compact_schema}")
    print("=" * 104)
    return 0


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description="Shared Blackboard CLI for Agent Swarm demos.")
    parser.add_argument("--board", help="Path to board.jsonl (or set BLACKBOARD_FILE env var)")
    sub = parser.add_subparsers(dest="subcommand", required=True)

    p_init = sub.add_parser("init", help="Initialize a fresh board.jsonl")
    p_init.add_argument("--goal", default="FEAT-AUDIT End-to-End Swarm Delivery")
    p_init.set_defaults(func=cmd_init)

    p_add = sub.add_parser("add-task", help="Register a pending task on the board")
    p_add.add_argument("--id", required=True)
    p_add.add_argument("--title", required=True)
    p_add.set_defaults(func=cmd_add_task)

    p_claim = sub.add_parser("claim-task", help="Atomically claim a pending task")
    p_claim.add_argument("--id", required=True)
    p_claim.add_argument("--agent", required=True)
    p_claim.set_defaults(func=cmd_claim_task)

    p_done = sub.add_parser("complete-task", help="Mark a claimed task as done")
    p_done.add_argument("--id", required=True)
    p_done.add_argument("--agent", required=True)
    p_done.add_argument("--summary", default="")
    p_done.set_defaults(func=cmd_complete_task)

    p_post = sub.add_parser("post", help="Post a typed @mention message to the blackboard")
    p_post.add_argument("--from", dest="sender", required=True)
    p_post.add_argument("--to", required=True, help="Comma/space separated @agent targets")
    p_post.add_argument("--type", choices=VALID_MSG_TYPES, required=True)
    p_post.add_argument("--msg", required=True)
    p_post.add_argument("--schema-json", help="Optional structured JSON contract attachment")
    p_post.set_defaults(func=cmd_post)

    p_wait_msg = sub.add_parser("wait-message", help="Block until a matching message appears")
    p_wait_msg.add_argument("--for", dest="recipient")
    p_wait_msg.add_argument("--from", dest="sender")
    p_wait_msg.add_argument("--type", choices=VALID_MSG_TYPES)
    p_wait_msg.add_argument("--timeout", type=float, default=20.0)
    p_wait_msg.set_defaults(func=cmd_wait_message)

    p_wait_tasks = sub.add_parser("wait-tasks", help="Block until comma-separated task IDs are done")
    p_wait_tasks.add_argument("--ids", required=True)
    p_wait_tasks.add_argument("--timeout", type=float, default=30.0)
    p_wait_tasks.set_defaults(func=cmd_wait_tasks)

    p_render = sub.add_parser("render-board", help="Pretty-print tasks and message timeline")
    p_render.set_defaults(func=cmd_render_board)

    return parser


def main() -> int:
    parser = build_parser()
    args = parser.parse_args()
    return args.func(args)


if __name__ == "__main__":
    raise SystemExit(main())
