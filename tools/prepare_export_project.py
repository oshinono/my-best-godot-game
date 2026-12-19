#!/usr/bin/env python3
"""Подготавливает временный project.godot перед headless-экспортом в CI:
1. Убирает editor-only автозагрузку _mcp_game_helper.
2. При заданном JEV_BASE_URL дописывает секцию [jev] из переменных окружения
   (JEV_BASE_URL, JEV_API_KEY, JEV_MODEL) без вывода секретов в лог.
"""

from __future__ import annotations

import json
import os
import pathlib
import sys


def strip_jev_section(lines: list[str]) -> list[str]:
    out: list[str] = []
    in_jev = False
    for line in lines:
        stripped = line.strip()
        if stripped.startswith("[") and stripped.endswith("]"):
            in_jev = stripped == "[jev]"
            if in_jev:
                continue
        if not in_jev:
            out.append(line)
    return out


def main() -> int:
    target = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else "project.godot")
    lines = target.read_text(encoding="utf-8").splitlines(True)

    # Убираем editor-only _mcp_game_helper и прежнюю секцию [jev], если она была.
    lines = [l for l in lines if not l.startswith("_mcp_game_helper=")]
    lines = strip_jev_section(lines)

    base_url = os.environ.get("JEV_BASE_URL", "").strip().rstrip("/")
    api_key = os.environ.get("JEV_API_KEY", "").strip()
    model = os.environ.get("JEV_MODEL", "").strip()

    content = "".join(lines)
    if base_url:
        if not content.endswith("\n"):
            content += "\n"
        jev_lines = ["\n[jev]\n\n", f"base_url={json.dumps(base_url)}\n"]
        if api_key:
            jev_lines.append(f"api_key={json.dumps(api_key)}\n")
        if model:
            jev_lines.append(f"model={json.dumps(model)}\n")
        content += "".join(jev_lines)

        scheme = base_url.split("://", 1)[0] if "://" in base_url else "unknown"
        print(
            f"[export] JevCafe enabled (scheme={scheme}, "
            f"api_key={'set' if api_key else 'empty'}, "
            f"model={model or 'default'})"
        )
    else:
        print("[export] JevCafe offline fallback (JEV_BASE_URL not set)")

    target.write_text(content, encoding="utf-8")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
