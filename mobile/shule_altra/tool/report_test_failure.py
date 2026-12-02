#!/usr/bin/env python3
"""Turn a failed `flutter test` log into GitHub annotations.

The default workflow output truncates the interesting part of a test log, which
turns a one-line assertion failure into a hunt. This script prints the failing
test names and their Expected/Actual lines first, as individual annotations, then
the whole log in chunks that fit inside GitHub's per-annotation limit.

Reads $RUNNER_TEMP/flutter-test.log. Never edits or deletes anything.
"""
from __future__ import annotations

import os
from pathlib import Path

# GitHub silently drops an annotation whose message is too long, so the log is
# split well below that limit. A dropped annotation is worse than none: it looks
# like the failure was never reported.
CHUNK = 5_000


def escape(text: str) -> str:
    return text.replace("%", "%25").replace("\r", "%0D").replace("\n", "%0A")


def failures(lines: list[str]) -> list[str]:
    """One annotation per failing test, with the assertion right under its name.

    GitHub shows annotations in file-line order, not in the order they were
    printed, so a failure's own name and its Expected/Actual have to travel
    together in one message or the reader has to match them up by hand.
    """
    out: list[str] = []
    for index, line in enumerate(lines):
        stripped = line.strip()
        if "[E]" not in stripped:
            continue
        detail = [stripped]
        for follow in lines[index + 1 : index + 12]:
            text = follow.strip()
            if text.startswith(("Expected:", "Actual:", "Which:", "Test failed")):
                detail.append(text)
            elif detail[-1].startswith(("Expected:", "Actual:", "Which:")) and text:
                break
        # Flutter prints an uncaught exception *above* the line that names the
        # test, so the cause is behind the name. Walk back to the exception
        # header rather than trusting the reader to find it elsewhere.
        header = -1
        for back in range(index - 1, max(-1, index - 120), -1):
            if "EXCEPTION CAUGHT" in lines[back] or "The following" in lines[back]:
                header = back
                break
        if header >= 0:
            cause = [text.strip() for text in lines[header : index] if text.strip()]
            detail = cause[-18:] + detail
        out.append("::error::" + escape(" | ".join(detail))[:1400])
        if len(out) >= 25:
            break
    return out


def report(lines: list[str]) -> list[str]:
    """The exact `::error::` commands for a failing test log."""
    out = failures(lines)
    # The summary is at the end of a Flutter test log, so the tail is what has
    # the answers; the head is a list of tests that passed.
    body = "\n".join(lines)
    chunks = [body[start : start + CHUNK] for start in range(0, len(body), CHUNK)]
    for chunk in chunks[-6:]:
        out.append("::error::" + escape(chunk))
    return out


def main() -> None:
    path = Path(os.environ["RUNNER_TEMP"]) / "flutter-test.log"
    lines = path.read_text(encoding="utf-8", errors="replace").splitlines()
    for command in report(lines):
        print(command)


if __name__ == "__main__":
    main()
