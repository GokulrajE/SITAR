"""Generate one picture with Codex's built-in image tool, from a prompt document.

    python tools/codex_image.py <prompt-doc.md> <file-stem> [reference.png ...] [--out <folder>]

Example:
    python tools/codex_image.py docs/LAUNCHER_SKILL_ART_PROMPTS.md skill_memory assets/images/launcher/skill_movement.png

The document has sections headed "## ... `<file-stem>.png` ..." with the prompt in a ``` block.
A section headed "## Shared ..." is appended to every prompt in that document.
The result is saved to <folder>/<file-stem>.png; the folder defaults to assets/images/launcher.
Uses the Codex CLI bundled with the VS Code ChatGPT extension (signed in with ChatGPT).
"""
import glob
import os
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "assets/images/launcher"


def find_codex() -> str:
    found = sorted(glob.glob(os.path.expanduser(
        "~/.vscode/extensions/openai.chatgpt-*/bin/windows-x86_64/codex.exe")))
    if not found:
        raise SystemExit("Codex CLI not found; install the ChatGPT extension in VS Code.")
    return found[-1]


def main() -> None:
    args = sys.argv[1:]
    out_dir = OUT_DIR
    if "--out" in args:
        i = args.index("--out")
        out_dir = (ROOT / args[i + 1]).resolve()
        del args[i:i + 2]
    if len(args) < 2:
        raise SystemExit(__doc__)
    doc = (ROOT / args[0]).read_text(encoding="utf-8")
    name = args[1]
    sections = doc.split("\n## ")[1:]
    shared = next((s for s in sections if s.startswith("Shared")), None)
    section = next(s for s in sections if f"`{name}.png`" in s.split("\n", 1)[0])
    brief = re.search(r"```\n(.*?)```", section, re.S).group(1).strip()
    if shared:
        brief += "\n\n" + re.search(r"```\n(.*?)```", shared, re.S).group(1).strip()
    out_dir.mkdir(parents=True, exist_ok=True)
    out = out_dir / f"{name}.png"
    prompt = f"""Use your built-in image generation tool to create exactly ONE image, at the size given in the art brief.
Do not write any code to draw it. After it is generated, copy the generated PNG file to:
{out}
Overwrite if it exists. Create no other files. Finally reply with only the saved path.

ART BRIEF:
{brief}
"""
    cmd = [find_codex(), "exec", "-s", "workspace-write", "-C", str(ROOT), "--skip-git-repo-check"]
    for ref in args[2:]:
        cmd += ["-i", str((ROOT / ref).resolve())]
    cmd.append("-")
    result = subprocess.run(cmd, input=prompt, text=True, encoding="utf-8", capture_output=True, timeout=900)
    print(result.stdout[-800:])
    print("SAVED" if out.exists() else "MISSING", out)


if __name__ == "__main__":
    main()
