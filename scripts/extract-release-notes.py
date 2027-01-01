#!/usr/bin/env python3
import argparse
import os
import re
import subprocess
from pathlib import Path


def run(cmd):
    return subprocess.check_output(cmd, text=True).strip()


def extract_changelog_section(changelog_path: Path, version: str):
    if not changelog_path.exists():
        return None
    text = changelog_path.read_text(encoding="utf-8")
    pattern = re.compile(
        rf"^##\s+v?{re.escape(version)}(?:\s+-\s+[^\n]+)?\s*\n(.*?)(?=^##\s+|\Z)",
        re.MULTILINE | re.DOTALL,
    )
    m = pattern.search(text)
    if m:
        body = m.group(1).strip()
        return body if body else None
    return None


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--version", required=True)
    parser.add_argument("--repo", required=True)
    parser.add_argument("--dist-dir", required=True)
    parser.add_argument("--root", default=".")
    parser.add_argument("--output", required=True)
    args = parser.parse_args()

    version = args.version.lstrip("v")
    tag = f"v{version}"
    root = Path(args.root)
    dist_dir = Path(args.dist_dir)

    lines = [f"## MicDock {tag}", ""]

    en_notes = extract_changelog_section(root / "CHANGELOG.md", version)
    zh_notes = extract_changelog_section(root / "CHANGELOG.zh-CN.md", version)

    if en_notes:
        lines.append(en_notes)
        lines.append("")
        if zh_notes:
            lines.append("---")
            lines.append("")
            lines.append(zh_notes)
            lines.append("")
    else:
        try:
            tags = run(["git", "tag", "--list", "v[0-9]*", "--sort=-v:refname"]).splitlines()
            prev_tag = next((t for t in tags if t != tag), None)
            if prev_tag:
                commits = run(["git", "log", f"{prev_tag}..HEAD", "--no-merges", "--pretty=format:- %s (%h)"])
                lines.append("### Changes")
                lines.append("")
                lines.append(commits or "- Maintenance and packaging update.")
                lines.append("")
                lines.append(f"**Full Changelog**: https://github.com/{args.repo}/compare/{prev_tag}...{tag}")
                lines.append("")
            else:
                commits = run(["git", "log", "-n", "15", "--no-merges", "--pretty=format:- %s (%h)"])
                lines.append("### Changes")
                lines.append("")
                lines.append(commits or "- Initial release.")
                lines.append("")
        except Exception:
            lines.append("- Automated build and release.")
            lines.append("")

    dmg_name = f"MicDock-{tag}-macOS.dmg"
    sums_path = dist_dir / "SHA256SUMS.txt"
    lines.append("### Install")
    lines.append("")
    lines.append(f"1. Download `{dmg_name}` and drag `MicDock.app` into `/Applications`.")
    lines.append("2. Ad-hoc signed build — run once before first launch if Gatekeeper prompts:")
    lines.append("   ```sh")
    lines.append("   xattr -cr /Applications/MicDock.app")
    lines.append("   ```")
    lines.append("")

    if sums_path.exists():
        lines.append("### SHA-256")
        lines.append("")
        lines.append("```text")
        lines.append(sums_path.read_text(encoding="utf-8").strip())
        lines.append("```")
        lines.append("")

    out_path = Path(args.output)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text("\n".join(lines).strip() + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
