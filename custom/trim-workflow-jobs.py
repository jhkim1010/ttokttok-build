#!/usr/bin/env python3
"""flutter-build.yml 에서 TtokTtok 에 필요 없는 작업을 꺼서 빌드 대기 시간을 줄입니다.

남는 것: Windows 64비트 (flutter), macOS Apple Silicon/Intel 과 그 준비 작업.
Windows ARM 은 matrix 항목을 지워서 뺍니다.
꺼지는 작업에는 `if: ${{ false }}  # TtokTtok: off` 가 붙습니다. 여러 번 실행해도 됩니다.
사용법: python3 trim-workflow-jobs.py .github/workflows/flutter-build.yml
"""
import re
import sys

OFF = [
    "generate-sbom",
    "build-for-windows-sciter",
    "build-rustdesk-ios",
    "publish_unsigned",
    "build-rustdesk-android",
    "build-rustdesk-android-universal",
    "build-rustdesk-linux",
    "build-rustdesk-linux-riscv64",
    "build-rustdesk-linux-sciter",
    "build-appimage",
    "build-flatpak",
]
OFF_LINE = "    if: ${{ false }}  # TtokTtok: off"

path = sys.argv[1]
lines = open(path, encoding="utf-8").read().split("\n")
out, i, done = [], 0, set()
while i < len(lines):
    line = lines[i]
    if line is None:
        i += 1
        continue
    out.append(line)
    m = re.match(r"^  ([A-Za-z0-9_-]+):\s*$", line)
    if m and m.group(1) in OFF:
        done.add(m.group(1))
        out.append(OFF_LINE)
        # 작업 머리 부분(들여쓰기 4칸)의 기존 if 줄은 지운다
        j = i + 1
        while j < len(lines) and (lines[j].startswith("    ") or not lines[j].strip()):
            if re.match(r"^    if:", lines[j]):
                lines[j] = None
            if re.match(r"^    steps:", lines[j] or ""):
                break
            j += 1
    i += 1

# Windows ARM matrix 항목 제거 ("- {" 로 시작해 "}" 로 끝나는 여러 줄 블록)
ARM_KEYS = ("target: aarch64-pc-windows-msvc,", "target: windows-11-arm,")
text = "\n".join(out)
text, n_arm = re.subn(
    r"\n {10}- \{\n(?: {14}[^\n]*\n)*? {12}\}",
    lambda m: "" if any(k in m.group(0) for k in ARM_KEYS) else m.group(0),
    text,
)
out = text.split("\n")
if any(k in line and not line.lstrip().startswith("#") for line in out for k in ARM_KEYS):
    sys.exit("Windows ARM 항목을 다 지우지 못함")

missing = set(OFF) - done
if missing:
    sys.exit(f"작업을 찾지 못함: {sorted(missing)}")
open(path, "w", encoding="utf-8").write("\n".join(out))
print(f"꺼진 작업 {len(done)}개: {', '.join(OFF)}")
