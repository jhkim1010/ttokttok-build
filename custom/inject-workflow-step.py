#!/usr/bin/env python3
"""flutter-build.yml 의 각 빌드 job에서 소스 checkout 직후에
'내 서버 적용' 단계를 넣습니다. Fork 저장소 루트에서 한 번 실행하고 결과를 커밋하십시오.

    python3 custom/inject-workflow-step.py [.github/workflows/flutter-build.yml]

- submodules: recursive 로 RustDesk 소스를 받는 checkout 단계만 대상으로 합니다.
- 이미 넣은 곳은 건너뛰므로 여러 번 실행해도 안전합니다.
- 원본 RustDesk를 다시 merge 하면 단계가 사라질 수 있으니 그때 다시 실행하십시오.
"""
import re
import sys

MARKER = "Apply custom server (coolDesk)"
STEP = """\
- name: {marker}
  shell: bash
  env:
    RENDEZVOUS_SERVER: ${{{{ secrets.RENDEZVOUS_SERVER }}}}
    RS_PUB_KEY: ${{{{ secrets.RS_PUB_KEY }}}}
  run: bash ./custom/apply-custom-server.sh
""".format(marker=MARKER)

# GitHub Windows 빌드 머신에 unzip 이 없어져 flutter-action 이 Flutter 압축을 풀지 못하는 문제 대응.
# Windows 기본 tar.exe(zip 지원)로 동작하는 최소한의 unzip 을 PATH 에 넣습니다.
UNZIP_MARKER = "Provide unzip for flutter-action (coolDesk)"
UNZIP_STEP = """\
- name: {marker}
  if: runner.os == 'Windows'
  shell: bash
  run: |
    if command -v unzip >/dev/null 2>&1; then echo "unzip already available"; exit 0; fi
    d="$RUNNER_TEMP/coolDesk-bin"; mkdir -p "$d"
    cat > "$d/unzip" <<'EOF'
    #!/usr/bin/env bash
    # minimal unzip: unzip [-q] [-o] ARCHIVE [-d DEST]  (Windows bsdtar)
    a=""; dest="."
    while [ $# -gt 0 ]; do
      case "$1" in -d) dest="$2"; shift ;; -*) ;; *) a="$1" ;; esac
      shift
    done
    mkdir -p "$dest"
    exec /c/Windows/System32/tar.exe -xf "$(cygpath -w "$a")" -C "$(cygpath -w "$dest")"
    EOF
    chmod +x "$d/unzip"
    cygpath -w "$d" >> "$GITHUB_PATH"
    echo "unzip shim installed at $d"
""".format(marker=UNZIP_MARKER)


def main() -> int:
    path = sys.argv[1] if len(sys.argv) > 1 else ".github/workflows/flutter-build.yml"
    with open(path, encoding="utf-8") as f:
        lines = f.read().split("\n")

    out = []
    i = 0
    inserted = skipped = 0
    unzip_inserted = unzip_skipped = 0
    while i < len(lines):
        line = lines[i]
        m = re.match(r"^(\s*)- (?:name: .*|uses: actions/checkout@.*|uses: subosito/flutter-action@.*)$", line)
        if not m:
            out.append(line)
            i += 1
            continue

        # 단계 하나(같은 들여쓰기의 다음 '- ' 또는 상위 블록까지)를 통째로 읽음
        indent = m.group(1)
        j = i + 1
        while j < len(lines):
            nxt = lines[j]
            if nxt.strip() and (len(nxt) - len(nxt.lstrip())) <= len(indent):
                break
            j += 1
        block = lines[i:j]
        text = "\n".join(block)

        # Flutter 설치 단계 바로 앞에 unzip 제공 단계 삽입
        if re.search(r"uses: subosito/flutter-action@", text):
            recent = "\n".join(out[-30:])
            if UNZIP_MARKER in recent:
                unzip_skipped += 1
            else:
                out.extend(indent + s if s else s for s in UNZIP_STEP.rstrip("\n").split("\n"))
                out.append("")
                unzip_inserted += 1
        out.extend(block)

        is_source_checkout = (
            re.search(r"uses: actions/checkout@", text)
            and re.search(r"submodules:\s*recursive", text)
            and not re.search(r"^\s*(repository|path):", text, re.M)
        )
        if is_source_checkout:
            # 이미 바로 뒤에 넣어져 있으면 건너뜀
            following = "\n".join(lines[j:j + 3])
            if MARKER in following:
                skipped += 1
            else:
                # 단계 블록 끝의 빈 줄 앞에 삽입
                trailing = []
                while out and out[-1].strip() == "":
                    trailing.append(out.pop())
                out.append("")
                out.extend(indent + s if s else s for s in STEP.rstrip("\n").split("\n"))
                out.extend(trailing)
                inserted += 1
        i = j

    if inserted == 0 and skipped == 0:
        print("checkout 단계를 찾지 못했습니다. 원본 워크플로 구조가 바뀌었는지 확인하십시오.", file=sys.stderr)
        return 1

    with open(path, "w", encoding="utf-8") as f:
        f.write("\n".join(out))
    print(f"{path}: 서버 적용 {inserted}곳 추가({skipped}곳 이미 있음), "
          f"unzip 제공 {unzip_inserted}곳 추가({unzip_skipped}곳 이미 있음)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
