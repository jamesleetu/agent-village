#!/usr/bin/env python3
"""~/.claude/settings.json 에 에이전트 마을 훅을 넣거나 뺀다.
사용: hooks.py install | uninstall"""
import json, os, shutil, sys

SETTINGS = os.path.expanduser("~/.claude/settings.json")
MARK = "# agent-village"
# 훅 입력 JSON을 한 줄로 만들어 이벤트 파일 끝에 덧붙인다. 실패해도 Claude를 막지 않는다.
CMD = ('d="$HOME/Library/Application Support/AgentVillage"; mkdir -p "$d"; '
       'l=$(tr -d \'\\n\\r\'); printf \'%s\\n\' "$l" >> "$d/events.jsonl"; true ' + MARK)
EVENTS = ["SessionStart", "UserPromptSubmit", "PreToolUse", "PostToolUse", "PostToolUseFailure",
          "PermissionRequest", "Notification", "Stop", "SubagentStop", "SessionEnd"]
TOOL_EVENTS = {"PreToolUse", "PostToolUse", "PostToolUseFailure", "PermissionRequest"}

def strip(hooks):
    for ev in list(hooks):
        groups = []
        for g in hooks[ev]:
            g = dict(g)
            g["hooks"] = [h for h in g.get("hooks", []) if MARK not in h.get("command", "")]
            if g["hooks"]:
                groups.append(g)
        if groups:
            hooks[ev] = groups
        else:
            del hooks[ev]

def main():
    if len(sys.argv) != 2 or sys.argv[1] not in ("install", "uninstall"):
        sys.exit(__doc__)
    with open(SETTINGS) as f:
        d = json.load(f)
    backup = SETTINGS + ".bak-agentvillage"
    if not os.path.exists(backup):
        shutil.copy2(SETTINGS, backup)
    hooks = d.setdefault("hooks", {})
    strip(hooks)
    if sys.argv[1] == "install":
        for ev in EVENTS:
            g = {"hooks": [{"type": "command", "command": CMD, "timeout": 5}]}
            if ev in TOOL_EVENTS:
                g = {"matcher": "*", **g}
            hooks.setdefault(ev, []).append(g)
    if not hooks:
        del d["hooks"]
    tmp = SETTINGS + ".tmp-agentvillage"
    with open(tmp, "w") as f:
        json.dump(d, f, indent=2, ensure_ascii=False)
        f.write("\n")
    os.replace(tmp, SETTINGS)
    print(f"{sys.argv[1]} 완료 (백업: {backup})")

if __name__ == "__main__":
    main()
