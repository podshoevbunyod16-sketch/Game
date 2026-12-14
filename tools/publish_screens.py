#!/usr/bin/env python3
"""Push the rendered screenshots to a scratch branch (refs/heads/ci-screens).

CI job logs and artifacts are awkward to reach from outside a workflow, so the
screenshots are committed to a throwaway branch with plain git plumbing. The
build tree is never checked out or modified.
"""
import os
import subprocess
import sys


def run(args, check=False):
    result = subprocess.run(args, capture_output=True, text=True)
    out = (result.stderr or result.stdout).strip()
    print("$", " ".join(args[:3]), "->", result.returncode)
    if out:
        print("   ", out[:400])
    if check and result.returncode != 0:
        sys.exit(result.returncode)
    return result


def main() -> int:
    if not os.path.isdir("screenshots"):
        print("no screenshots directory; nothing to publish")
        return 0
    files = sorted(f for f in os.listdir("screenshots") if f.endswith(".png"))
    print("screenshots to publish:", len(files))
    if not files:
        return 0
    sha = os.environ.get("GITHUB_SHA", "local")[:7]
    repo = os.environ.get("GITHUB_REPOSITORY", "")
    token = os.environ.get("GH_TOKEN", "")
    if not repo or not token:
        print("missing repository or token; skipping publish")
        return 0
    run(["git", "config", "user.email", "ci@example.invalid"], check=True)
    run(["git", "config", "user.name", "ci-probe"], check=True)
    run(["git", "add", "-f", "screenshots"], check=True)
    tree = run(["git", "write-tree"], check=True).stdout.strip()
    commit = run(
        ["git", "commit-tree", tree, "-m", "screens: " + sha], check=True
    ).stdout.strip()
    print("commit", commit[:12])
    url = "https://x-access-token:%s@github.com/%s.git" % (token, repo)
    run(["git", "push", "-f", url, commit + ":refs/heads/ci-screens"], check=True)
    print("published screenshots for", sha)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
