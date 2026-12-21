#!/usr/bin/env python3
"""比对上游 QiuSimons/YAOF，输出建议合入/需要人工处理的内容（Markdown）。"""

import difflib
import subprocess
import sys
from pathlib import Path


def run(cmd, cwd=None):
    return subprocess.run(
        cmd,
        cwd=cwd,
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
    )


def git_lines(args, cwd):
    return [line for line in run(["git", *args], cwd=cwd).stdout.splitlines() if line.strip()]


def list_files(root):
    files = git_lines(["ls-files"], cwd=root)
    if files:
        return files
    return sorted(
        str(p.relative_to(root)).replace("\\", "/")
        for p in root.rglob("*")
        if p.is_file() and ".git" not in p.parts
    )


def parse_packages(path):
    active, excluded = [], []
    if not path.exists():
        return active, excluded
    for line in path.read_text(encoding="utf-8", errors="replace").splitlines():
        token = line.strip()
        if not token or token.startswith("#"):
            continue
        if token.startswith("-"):
            excluded.append(token[1:])
        else:
            active.append(token)
    return active, excluded


def diff_counts(old_lines, new_lines):
    added = removed = 0
    for line in difflib.unified_diff(old_lines, new_lines, lineterm="", n=0):
        if line.startswith(("+++", "---", "@@")):
            continue
        if line.startswith("+"):
            added += 1
        elif line.startswith("-"):
            removed += 1
    return added, removed


def unified_diff(old_lines, new_lines, old_label, new_label, limit=80):
    lines = list(difflib.unified_diff(old_lines, new_lines, fromfile=old_label, tofile=new_label, lineterm=""))
    if len(lines) > limit:
        lines = lines[:limit] + [f"... (diff 过长，仅显示前 {limit} 行)"]
    return lines


def render_package_section(title, our_file, upstream_file):
    out = [f"### {title}", ""]
    our_active, our_excluded = parse_packages(our_file)
    up_active, up_excluded = parse_packages(upstream_file)
    our_active_set, our_excluded_set = set(our_active), set(our_excluded)
    up_active_set, up_excluded_set = set(up_active), set(up_excluded)

    suggest = sorted(up_active_set - our_active_set - our_excluded_set)
    excluded = sorted(up_active_set & our_excluded_set)
    local_only = sorted(our_active_set - up_active_set)
    stale_excluded = sorted(our_excluded_set - up_active_set - up_excluded_set)
    upstream_dropped = sorted(our_active_set & up_excluded_set)
    common = sorted(up_active_set & our_active_set)

    out.append(f"- 上游启用 {len(up_active_set)} 个，本地启用 {len(our_active_set)} 个，两边一致 {len(common)} 个")
    out.append("")

    out.append(f"**建议评估合入（上游已启用、本地既未启用也未排除）：{len(suggest)} 个**")
    out.append("")
    if suggest:
        for pkg in suggest:
            out.append(f"- `{pkg}`")
    else:
        out.append("- 无")
    out.append("")

    out.append(f"**本地已取消的上游预装：{len(excluded)} 个（无需处理）**")
    out.append("")
    if excluded:
        out.append("- " + "、".join(f"`{p}`" for p in excluded))
    else:
        out.append("- 无")
    out.append("")

    out.append(f"**仅本地包含（自定义预装，或上游已移除）：{len(local_only)} 个**")
    out.append("")
    if local_only:
        out.append("- " + "、".join(f"`{p}`" for p in local_only))
    else:
        out.append("- 无")
    out.append("")

    if stale_excluded:
        out.append(f"**本地排除但上游列表未出现（如防止依赖自动选中的项，可按需保留）：{len(stale_excluded)} 个**")
        out.append("")
        out.append("- " + "、".join(f"`{p}`" for p in stale_excluded))
        out.append("")

    if upstream_dropped:
        out.append(f"**上游已排除但本地仍启用（需确认是否移除）：{len(upstream_dropped)} 个**")
        out.append("")
        out.append("- " + "、".join(f"`{p}`" for p in upstream_dropped))
        out.append("")

    return out


def main():
    if len(sys.argv) < 2:
        print("Usage: compare-upstream.py <upstream_dir> [max_commits] [upstream_label]", file=sys.stderr)
        return 1

    our_root = Path(__file__).resolve().parent.parent
    upstream = Path(sys.argv[1]).resolve()
    max_commits = int(sys.argv[2]) if len(sys.argv) > 2 else 20
    label = sys.argv[3] if len(sys.argv) > 3 else "upstream"

    up_rev = run(["git", "rev-parse", "--short", "HEAD"], cwd=upstream).stdout.strip()
    up_date = run(["git", "log", "-1", "--format=%ad", "--date=short"], cwd=upstream).stdout.strip()
    our_rev = run(["git", "rev-parse", "--short", "HEAD"], cwd=our_root).stdout.strip()
    our_branch = run(["git", "rev-parse", "--abbrev-ref", "HEAD"], cwd=our_root).stdout.strip()

    out = [
        "## 上游比对报告",
        "",
        f"- 上游：`{label}` @ `{up_rev}`（{up_date}）",
        f"- 本地：`{our_branch}` @ `{our_rev}`",
        "- 说明：本仓库为独立历史，无法直接 merge 上游；以下为按文件与包列表的比对建议。",
        "",
    ]

    # 上游最近提交
    out += [f"### 上游最近 {max_commits} 条提交", ""]
    log = run(
        ["git", "log", f"-n{max_commits}", "--date=short", "--pretty=format:%h%x09%ad%x09%s"],
        cwd=upstream,
    ).stdout.strip()
    if log:
        out += ["| 提交 | 日期 | 说明 |", "| --- | --- | --- |"]
        for line in log.splitlines():
            parts = line.split("\t", 2)
            if len(parts) == 3:
                sha, date, subject = parts
                subject = subject.replace("|", "\\|")
                out.append(f"| `{sha}` | {date} | {subject} |")
    else:
        out.append("- 无法读取上游提交记录")
    out.append("")

    # 包列表建议
    out += render_package_section(
        "预装包建议（`profiles/packages.common`）",
        our_root / "profiles/packages.common",
        upstream / "profiles/packages.common",
    )
    if (upstream / "profiles/packages.rockchip").exists() or (our_root / "profiles/packages.rockchip").exists():
        out += render_package_section(
            "平台包建议（`profiles/packages.rockchip`）",
            our_root / "profiles/packages.rockchip",
            upstream / "profiles/packages.rockchip",
        )

    # 文件差异
    our_files = set(list_files(our_root))
    up_files = set(list_files(upstream))
    common = sorted(our_files & up_files)
    only_ours = sorted(our_files - up_files)
    only_up = sorted(up_files - our_files)

    modified = []
    diffs = []
    for rel in common:
        old = (upstream / rel).read_text(encoding="utf-8", errors="replace").splitlines()
        new = (our_root / rel).read_text(encoding="utf-8", errors="replace").splitlines()
        if old == new:
            continue
        added, removed = diff_counts(old, new)
        modified.append((rel, added, removed))
        if rel != "profiles/packages.common":
            diffs.append((rel, unified_diff(old, new, f"upstream/{rel}", f"local/{rel}")))

    out += ["### 文件差异概览", ""]
    if modified:
        out += ["| 本地已有且与上游不同（需人工比对） | 相对上游 +行 / -行 |", "| --- | --- |"]
        for rel, added, removed in modified:
            out.append(f"| `{rel}` | +{added} / -{removed} |")
    else:
        out.append("- 本地已有的文件与上游完全一致")
    out.append("")

    if only_up:
        out.append("**仅上游存在（本地未包含，可按需引入）**")
        out.append("")
        out += [f"- `{p}`" for p in only_up]
        out.append("")

    if only_ours:
        out.append("**仅本地存在（自定义/裁剪保留）**")
        out.append("")
        out += [f"- `{p}`" for p in only_ours]
        out.append("")

    if diffs:
        out += ["### 非包列表文件差异详情", ""]
        for rel, lines in diffs:
            out += [f"<details><summary><code>{rel}</code></summary>", "", "```diff", *lines, "```", "", "</details>", ""]

    print("\n".join(out))
    return 0


if __name__ == "__main__":
    sys.exit(main())
