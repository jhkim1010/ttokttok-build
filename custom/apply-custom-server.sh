#!/usr/bin/env bash
# RustDesk 소스의 기본 서버 주소와 공개키를 내 서버 값으로 바꿉니다.
# GitHub Actions에서 checkout 직후에 실행됩니다 (inject-workflow-step.py 가 단계를 넣어 줌).
# 로컬에서 쓸 때: RENDEZVOUS_SERVER=1.2.3.4 RS_PUB_KEY=xxxx= bash custom/apply-custom-server.sh
set -euo pipefail

CONFIG="${CONFIG_RS:-libs/hbb_common/src/config.rs}"
: "${RENDEZVOUS_SERVER:?RENDEZVOUS_SERVER (서버 주소) Secret이 비어 있습니다}"
: "${RS_PUB_KEY:?RS_PUB_KEY (공개키) Secret이 비어 있습니다}"
# Secret에 실수로 들어간 공백·줄바꿈 제거
RENDEZVOUS_SERVER="$(printf '%s' "$RENDEZVOUS_SERVER" | tr -d '[:space:]')"
RS_PUB_KEY="$(printf '%s' "$RS_PUB_KEY" | tr -d '[:space:]')"

# 입력값 검사: 따옴표·공백 등 소스를 깨뜨릴 문자가 없어야 함
if ! [[ $RENDEZVOUS_SERVER =~ ^[A-Za-z0-9.:-]+$ ]]; then
  echo "RENDEZVOUS_SERVER 형식이 잘못됐습니다 (예: 203.0.113.10 또는 desk.example.com)" >&2; exit 1
fi
if ! [[ $RS_PUB_KEY =~ ^[A-Za-z0-9+/]{43}=$ ]]; then
  echo "RS_PUB_KEY 형식이 잘못됐습니다 (id_ed25519.pub 내용, 44자, = 로 끝남)" >&2; exit 1
fi
[[ -f $CONFIG ]] || { echo "$CONFIG 가 없습니다. submodules: recursive 로 checkout 했는지 확인하십시오." >&2; exit 1; }

grep -q '^pub const RENDEZVOUS_SERVERS: &\[&str\] = &\[' "$CONFIG" \
  || { echo "config.rs 에서 RENDEZVOUS_SERVERS 줄을 찾지 못했습니다 (원본 구조가 바뀜)" >&2; exit 1; }
grep -q '^pub const RS_PUB_KEY: &str = "' "$CONFIG" \
  || { echo "config.rs 에서 RS_PUB_KEY 줄을 찾지 못했습니다 (원본 구조가 바뀜)" >&2; exit 1; }

perl -i.bak -pe '
  s/^(pub const RENDEZVOUS_SERVERS: &\[&str\] = &\[).*(\];)\s*$/$1"$ENV{RENDEZVOUS_SERVER}"$2\n/;
  s/^(pub const RS_PUB_KEY: &str = ").*(";)\s*$/$1$ENV{RS_PUB_KEY}$2\n/;
' "$CONFIG"
rm -f "$CONFIG.bak"

# 확인
grep -qF "pub const RENDEZVOUS_SERVERS: &[&str] = &[\"$RENDEZVOUS_SERVER\"];" "$CONFIG" \
  || { echo "서버 주소 교체 실패" >&2; exit 1; }
grep -qF "pub const RS_PUB_KEY: &str = \"$RS_PUB_KEY\";" "$CONFIG" \
  || { echo "공개키 교체 실패" >&2; exit 1; }
# 데스크톱 기본 보기 방식: 원본 크기(original) → 창에 맞춤(adaptive)
# 원본 줄:  keys::OPTION_VIEW_STYLE => self.get_string(key, "original", vec!["adaptive"]),
VIEW_OLD='keys::OPTION_VIEW_STYLE => self.get_string(key, "original", vec!["adaptive"]),'
VIEW_NEW='keys::OPTION_VIEW_STYLE => self.get_string(key, "adaptive", vec!["original"]),'
if grep -qF "$VIEW_OLD" "$CONFIG"; then
  VIEW_OLD="$VIEW_OLD" VIEW_NEW="$VIEW_NEW" perl -i.bak -pe 's/\Q$ENV{VIEW_OLD}\E/$ENV{VIEW_NEW}/' "$CONFIG"
  rm -f "$CONFIG.bak"
  grep -qF "$VIEW_OLD" "$CONFIG" && { echo "기본 보기 방식 교체 실패" >&2; exit 1; }
  echo "기본 보기 방식: adaptive (창에 맞춤)"
else
  echo "경고: 기본 보기 방식 줄을 찾지 못해 원래 값을 유지합니다 (빌드는 계속)" >&2
fi

# 앱 이름: RustDesk → TtokTtok
# (창 제목·설정 폴더·서비스 이름·macOS 앱 묶음 TtokTtok.app·Windows 설치 파일 이름이 바뀜)
APP_NAME_NEW="${APP_NAME_NEW:-TtokTtok}"
export APP_NAME_NEW
APP_OLD='pub static ref APP_NAME: RwLock<String> = RwLock::new("RustDesk".to_owned());'
if grep -qF "$APP_OLD" "$CONFIG"; then
  perl -i.bak -pe 's/(pub static ref APP_NAME: RwLock<String> = RwLock::new\(")RustDesk(")/$1$ENV{APP_NAME_NEW}$2/' "$CONFIG"
  rm -f "$CONFIG.bak"
fi
grep -qF "RwLock::new(\"$APP_NAME_NEW\".to_owned())" "$CONFIG" || { echo "앱 이름 교체 실패 (config.rs)" >&2; exit 1; }

ROOT="$(cd "$(dirname "$CONFIG")/../../.." && pwd)"
XCCONFIG="$ROOT/flutter/macos/Runner/Configs/AppInfo.xcconfig"
if [[ -f $XCCONFIG ]]; then
  perl -i -pe 's/^PRODUCT_NAME = .*/PRODUCT_NAME = $ENV{APP_NAME_NEW}/' "$XCCONFIG"
  grep -qx "PRODUCT_NAME = $APP_NAME_NEW" "$XCCONFIG" || { echo "macOS 앱 이름 교체 실패" >&2; exit 1; }
fi
PBX="$ROOT/flutter/macos/Runner.xcodeproj/project.pbxproj"
[[ -f $PBX ]] && perl -i -pe 's/\bRustDesk\.app\b/$ENV{APP_NAME_NEW}.app/g' "$PBX"
# build.py 가 service 바이너리를 앱 묶음 안에 복사할 때 쓰는 경로
[[ -f $ROOT/build.py ]] && perl -i -pe 's/\bRustDesk\.app\b/$ENV{APP_NAME_NEW}.app/g if m{build/macos/Build/Products}' "$ROOT/build.py"
RC="$ROOT/flutter/windows/runner/Runner.rc"
[[ -f $RC ]] && perl -i -pe 's/"RustDesk Remote Desktop"/"$ENV{APP_NAME_NEW} Remote Desktop"/; s/("ProductName", )"RustDesk"/$1"$ENV{APP_NAME_NEW}"/' "$RC"
# macOS 링크 스킴: 앱은 <앱이름 소문자>:// 를 받으므로 Info.plist 의 rustdesk 스킴도 바꾼다
PLIST="$ROOT/flutter/macos/Runner/Info.plist"
export SCHEME="$(echo "$APP_NAME_NEW" | tr '[:upper:]' '[:lower:]')"
if [ -f "$PLIST" ]; then
  perl -0pi -e 's{(<key>CFBundleURLSchemes</key>\s*<array>\s*<string>)rustdesk(</string>)}{$1$ENV{SCHEME}$2}' "$PLIST"
  grep -q "<string>$SCHEME</string>" "$PLIST" || { echo "Info.plist URL 스킴 변경 실패"; exit 1; }
fi
echo "앱 이름: $APP_NAME_NEW"

# 똑똑 모드: 기본 접속 승인 방식을 "클릭으로 허락"(approve-mode=click)으로
DEF_OLD='pub static ref DEFAULT_SETTINGS: RwLock<HashMap<String, String>> = Default::default();'
DEF_NEW='pub static ref DEFAULT_SETTINGS: RwLock<HashMap<String, String>> = RwLock::new(HashMap::from([("approve-mode".to_owned(), "click".to_owned())]));'
if grep -qF "$DEF_OLD" "$CONFIG"; then
  DEF_OLD="$DEF_OLD" DEF_NEW="$DEF_NEW" perl -i -pe 's/\Q$ENV{DEF_OLD}\E/$ENV{DEF_NEW}/' "$CONFIG"
fi
grep -qF "$DEF_NEW" "$CONFIG" || { echo "똑똑 모드 기본값 적용 실패" >&2; exit 1; }
echo "기본 승인 방식: 똑똑 모드 (click)"

# ID 는 항상 t 로 시작 (새 ID 는 t+숫자, 예전 숫자 ID 는 앞에 t 를 붙여 옮긴다)
perl -0pi -e 's/(log::info!\("Generated id \{\}", id\);\r?\n\s*)Some\(id\.to_string\(\)\)/${1}Some(format!("t{}", id))/' "$CONFIG"
perl -0pi -e 's/let new_id = rng\.gen_range\(1_000_000_000\.\.2_000_000_000\)\.to_string\(\);/let new_id = format!("t{}", rng.gen_range(1_000_000_000..2_000_000_000));/' "$CONFIG"
perl -0pi -e 's/(    pub fn get_id\(\) -> String \{\r?\n        let mut id = CONFIG\.read\(\)\.unwrap\(\)\.id\.clone\(\);\r?\n)/${1}        if !id.is_empty() && !id.starts_with(\x27t\x27) {\n            id = format!("t{}", id);\n            Config::set_id(&id);\n        }\n/' "$CONFIG"
perl -0pi -e 's/return Some\(\r?\n\s*rand::thread_rng\(\)\r?\n\s*\.gen_range\(1_000_000_000\.\.2_000_000_000\)\r?\n\s*\.to_string\(\),\r?\n\s*\);/return Some(format!("t{}", rand::thread_rng().gen_range(1_000_000_000..2_000_000_000)));/' "$CONFIG"
[ "$(grep -c 'format!("t{}"' "$CONFIG")" = 4 ] || { echo "ID t 접두어 적용 실패" >&2; exit 1; }
echo "ID 접두어: t"

# Android 앱 이름
AMANI="$ROOT/flutter/android/app/src/main/AndroidManifest.xml"
ASTR="$ROOT/flutter/android/app/src/main/res/values/strings.xml"
if [ -f "$AMANI" ]; then
  perl -pi -e 's/android:label="RustDesk"/android:label="$ENV{APP_NAME_NEW}"/; s/android:label="RustDesk Input"/android:label="$ENV{APP_NAME_NEW} Input"/' "$AMANI"
  perl -pi -e 's/RustDesk/$ENV{APP_NAME_NEW}/g' "$ASTR"
  grep -q "android:label=\"$APP_NAME_NEW\"" "$AMANI" || { echo "Android 앱 이름 변경 실패" >&2; exit 1; }
fi

echo "적용 완료: 서버=$RENDEZVOUS_SERVER"
grep -nE '^pub const (RENDEZVOUS_SERVERS|RS_PUB_KEY)' "$CONFIG"
