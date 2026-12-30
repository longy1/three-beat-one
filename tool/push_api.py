"""直连 push 被重置时的补推工具：gh CLI Git Data API 逐字节复刻提交链（AGENTS.md §4）。

把 origin/main..HEAD 的每个提交按 blob → tree → commit 复刻到远端，最后 PATCH
refs/heads/main（非强制）。校验铁律：每个 tree / commit 的 API 返回 sha 必须等于
本地 sha，任一不等立即中止、不改引用（远端残留的悬空对象无害）。

用法（在仓库根目录，需 gh 已登录）：
    python tool/push_api.py
前置：本地 refs/remotes/origin/main 须与远端一致（脚本会经 API 核对，不等即中止）。
限制：不支持带 gpgsig 等额外头的提交（API 无法复刻签名 → sha 不等而中止）、
子模块与符号链接条目。
"""
import base64, datetime, json, re, subprocess, sys

REPO = "longy1/three-beat-one"
BRANCH = "main"


def git(*args):
    return subprocess.run(["git", "-c", "core.quotePath=false", *args], check=True,
                          capture_output=True).stdout


def gh(method, path, body=None):
    cmd = ["gh", "api", "-X", method, path]
    data = None
    if body is not None:
        cmd += ["--input", "-"]
        data = json.dumps(body, ensure_ascii=False).encode("utf-8")
    p = subprocess.run(cmd, input=data, capture_output=True, timeout=180)
    if p.returncode != 0:
        sys.exit("gh api 失败 %s %s\n%s" % (method, path, p.stderr.decode("utf-8", "replace")))
    out = p.stdout.decode("utf-8").strip()
    return json.loads(out) if out else {}


def ls_tree(commit):
    entries = []
    for rec in git("ls-tree", "-r", "-z", commit).split(b"\0"):
        if not rec:
            continue
        meta, path = rec.split(b"\t", 1)
        mode, typ, sha = meta.decode("utf-8").split(" ")
        entries.append({"path": path.decode("utf-8"), "mode": mode, "type": typ, "sha": sha})
    return entries


def person(line):
    m = re.match(r"^(author|committer) (.*) <(.*)> (\d+) ([+-])(\d{2})(\d{2})$", line)
    assert m, line
    sign, hh, mm = m.group(5), int(m.group(6)), int(m.group(7))
    offset = datetime.timedelta(hours=hh, minutes=mm) * (1 if sign == "+" else -1)
    tz = datetime.timezone(offset)
    date = datetime.datetime.fromtimestamp(int(m.group(4)), tz).isoformat()
    return {"name": m.group(2), "email": m.group(3), "date": date}


def main():
    if len(sys.argv) > 1:
        sys.exit(__doc__)
    # Windows 控制台默认 GBK：进度行里的 ✓ 等字符会抛 UnicodeEncodeError，且崩溃点在改引用之前
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    tip = git("rev-parse", "HEAD").decode().strip()
    chain = [c.decode() for c in git("rev-list", "--reverse", "origin/main..HEAD").split()]
    if not chain:
        print("origin/main 已与 HEAD 一致（%s），无可推提交" % tip[:7])
        return
    if chain[-1] != tip:
        sys.exit("提交链末端 %s ≠ HEAD %s，中止" % (chain[-1][:7], tip[:7]))
    remote = gh("GET", "repos/%s/git/ref/heads/%s" % (REPO, BRANCH))["object"]["sha"]
    base = git("rev-parse", "origin/main").decode().strip()
    if remote != base:
        sys.exit("远端 %s ≠ 本地跟踪 %s：远端已变动，中止（不强制）" % (remote, base))
    print("远端 %s，待推 %d 个提交：%s" % (remote[:7], len(chain), " ".join(c[:7] for c in chain)))

    touched = set()
    for c in chain:
        for p in git("diff", "--name-only", "-z", c + "^", c).split(b"\0"):
            if p:
                touched.add(p.decode("utf-8"))
    trees = {c: ls_tree(c) for c in chain}

    created = set()
    n_blob = 0
    for c in chain:
        for e in trees[c]:
            if e["path"] not in touched or e["sha"] in created:
                continue
            raw = git("cat-file", "blob", e["sha"])
            resp = gh("POST", "repos/%s/git/blobs" % REPO,
                      {"content": base64.b64encode(raw).decode("ascii"), "encoding": "base64"})
            if resp["sha"] != e["sha"]:
                sys.exit("blob sha 不一致 %s：%s ≠ %s，中止" % (e["path"], resp["sha"], e["sha"]))
            created.add(e["sha"])
            n_blob += 1
    print("blob 就绪 %d 个（涉及 %d 个路径）" % (n_blob, len(touched)))

    for c in chain:
        local_tree = git("rev-parse", c + "^{tree}").decode().strip()
        resp = gh("POST", "repos/%s/git/trees" % REPO,
                  {"tree": [{"path": e["path"], "mode": e["mode"], "type": e["type"], "sha": e["sha"]}
                            for e in trees[c]]})
        if resp["sha"] != local_tree:
            sys.exit("tree sha 不一致 %s：API %s ≠ 本地 %s，中止" % (c[:7], resp["sha"], local_tree))
        raw = git("cat-file", "commit", c)
        head, message = raw.split(b"\n\n", 1)
        lines = head.decode("utf-8").split("\n")
        parents = [l.split(" ")[1] for l in lines if l.startswith("parent ")]
        resp = gh("POST", "repos/%s/git/commits" % REPO, {
            "message": message.decode("utf-8"), "tree": local_tree, "parents": parents,
            "author": person(next(l for l in lines if l.startswith("author "))),
            "committer": person(next(l for l in lines if l.startswith("committer ")))})
        if resp["sha"] != c:
            sys.exit("commit sha 不一致：API %s ≠ 本地 %s，中止（不改引用）" % (resp["sha"], c))
        print("  ✓ tree %s / commit %s" % (local_tree[:7], c[:7]))

    resp = gh("PATCH", "repos/%s/git/refs/heads/%s" % (REPO, BRANCH), {"sha": tip, "force": False})
    if resp["object"]["sha"] != tip:
        sys.exit("引用更新结果异常：%s" % resp)
    git("update-ref", "refs/remotes/origin/main", tip)
    print("✓ refs/heads/%s → %s，本地跟踪引用已对齐" % (BRANCH, tip[:7]))


main()
