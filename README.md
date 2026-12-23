# 에이전트 마을 (AgentVillage)

![해 질 녘 마을에서 주민이 커밋할 때마다 성벽이 쌓이고, 완성되자 불꽃놀이가 열리는 모습](docs/village.gif)

Dock 바로 위에 사는 작은 픽셀 마을입니다. Claude Code·Codex 세션 하나가 주민 한 명이 되고,
에이전트가 하는 일이 마을 생활로 보입니다. `~/Downloads`에 파일이 들어오면 항구에 배가 들어옵니다.

## 주민이 하는 일

| 에이전트 동작 | 마을에서 |
|---|---|
| `Bash` 등 셸 명령 | 대장간에서 망치질 (굴뚝 연기) |
| `Edit` / `Write` | 목공소에서 작업 |
| `Read` / `Grep` / `Glob` | 도서관에서 조사 |
| `WebSearch` / `WebFetch` | 마을 밖 먼 길로 떠났다가 돌아옴 |
| `mcp__*` 도구 | 장터에서 거래 (마을 단계부터) |
| `Agent` / `Task` 서브에이전트 | 견습생이 따라다님 |
| 권한 승인 요청 | 손을 들고 🙋 승인 필요 |
| 응답 마침 (`Stop`) | 환호하고 ✅ 완료 표시, 경험치 +5 |
| 세션 종료 | 집으로 돌아감 |

이름표는 작업 폴더 이름입니다. 메뉴바 🏘 아이콘에 승인 대기·완료 수가 뜨고, 메뉴에서 주민별 현황을 볼 수 있습니다.

## 커밋으로 쌓는 성벽

에이전트가 git 커밋을 하면 마을 뒤에 성벽이 한 칸 쌓입니다. 60칸을 채우면 축제가 열리고, 다음 커밋부터 더 튼튼한 성벽으로 다시 쌓습니다.
나무 울타리, 돌담, 망루 성벽 순서이며 커밋 180개면 완성됩니다. 지금까지 쌓은 칸은 메뉴에서 볼 수 있습니다.

Claude Code와 Codex가 셸 명령으로 만든 커밋만 셉니다. 터미널에서 직접 한 커밋과 `--amend`는 세지 않습니다.

## 부르는 주민에게 가기

🙋 승인 대기나 ✅ 완료 주민을 마을에서 누르면 그 세션이 있는 창이 앞으로 나옵니다. 주민 위에 커서를 잠깐 멈추면 이름표가 커지고 손 모양 커서로 바뀌며, 그때만 클릭을 받습니다. 그냥 지나가며 누른 클릭은 아래 창으로 갑니다. 메뉴 **마을에서 주민 누르기**로 끌 수 있습니다. 메뉴바 목록에서는 모든 주민을 누를 수 있습니다.
기본 터미널은 정확한 탭까지 찾고, 다른 터미널과 편집기는 앱만 앞으로 가져옵니다. 처음 누를 때 macOS가 터미널 제어 권한을 묻습니다.

승인 대기가 3분을 넘으면 macOS 알림을 한 번 보내고, 알림을 눌러도 그 창으로 갑니다. 시간은 메뉴 **승인 대기 알림**에서 바꾸거나 끕니다. 같은 메뉴의 **시험 알림 보내기**로 알림이 잘 오는지 확인할 수 있습니다.

## 연결되는 도구

| 도구 | 방식 | 보이는 것 |
|---|---|---|
| Claude Code (터미널, IDE, 데스크톱 앱 Code 탭) | `~/.claude/settings.json` 훅 | 도구 사용, 승인 대기, 완료, 요청 첫 줄 (맨머리) |
| Codex (CLI, 데스크톱 앱) | `~/.codex/hooks.json` 훅. Codex에서 `/hooks`로 한 번 승인 필요 | 위와 같음, 이름표에 `· Codex` (검은 베레) |
| Claude 데스크톱 채팅, ChatGPT 앱 | 훅이 없어 앱이 켜져 있는지·앞에 떠 있는지만 봄 | 켜져 있으면 손님(여행자 두건), 앞에 띄우면 💬 대화 중 |

Codex의 `apply_patch`는 목공소, 셸은 대장간, `request_user_input`은 🙋 대기로 보입니다. 대화 앱 손님은 메뉴에서 끌 수 있습니다.

## 다운로드 항구

`~/Downloads`에 새 파일이 다 받아지면 배가 들어오고 짐꾼이 상자를 창고로 나릅니다.
그림·영상·문서·꾸러미(zip, dmg)·설계도(코드)는 색이 다른 상자가 되고, 음악 파일이 오면 악사가 내려 광장에서 공연합니다.
파일은 열지 않고 이름과 크기만 봅니다. 처음 실행하면 macOS가 다운로드 폴더 접근을 물어봅니다.

## 자리 비움 요약

키보드·마우스 입력이 10분 동안 없거나 화면이 잠기면 자리 비움으로 봅니다 (입력 내용은 보지 않고 마지막 입력 뒤 지난 시간만 봄, 권한 불필요).
자리 비운 동안 쉬거나 일을 마친 주민은 집에 들어가 자고(💤), 일하는 주민과 승인 대기 주민은 밖에 남습니다.
돌아오면 이장이 요약판을 띄웁니다: 완료한 주민, 지금 승인 대기 중인 주민, 도구 사용·화물·성장. 메뉴바에도 마지막 요약이 남습니다.

기준 시간 바꾸기: `defaults write com.jamesleetu.agentvillage awayMinutes 5`

## 그 밖에

- 실제 시각에 맞춘 낮과 밤 (밤엔 창문과 대장간에 불이 켜지고 별이 뜸)
- 실제 달에 맞춘 계절: 봄 꽃잎, 여름 초록, 가을 낙엽, 겨울 눈과 지붕 위 눈
- 가끔 비
- 성장: 야영지 → 마을(장터) → 읍(등대) → 도시(탑) → 성곽 도시(금빛 깃발). 단계가 오르면 불꽃놀이 축제
- 죽음·실패·손실 없음. 마을은 자라기만 합니다
- 가볍게: 가려지면 멈추고, 조용할 땐 절반만 그립니다. 메뉴 **화면 프레임**에서 고를 수 있습니다

  | 단계 | 움직일 때 초당 장수 | CPU (조용할 때 ~ 계속 움직일 때) |
  |---|---|---|
  | 절전 | 6 | 0.5~2% |
  | 기본 | 12 | 1~5% |
  | 부드럽게 | 24 | 3~9% |
  | 최대 | 30 | 최대 10% |

  **배터리 사용 중엔 절전**을 켜면 전원을 뽑을 때 자동으로 절전으로 바뀝니다.
- 화면을 덮어도 클릭은 통과하고(🙋, ✅ 주민 위에 커서를 멈췄을 때는 제외), 전체 화면 앱에선 보이지 않습니다. 메뉴에서 "다른 창 위에 항상 표시"를 끄면 바탕화면에서만 보입니다

## 설치

```sh
brew trust --cask jamesleetu/tap/agent-village   # 최신 Homebrew는 외부 tap을 한 번 신뢰해야 합니다
brew install --cask jamesleetu/tap/agent-village
```

또는 [최신 dmg](https://github.com/jamesleetu/agent-village/releases/latest)를 받아 응용 프로그램 폴더로 옮깁니다. Apple 공증을 받아 경고 없이 열립니다.
처음 실행하면 안내 창에서 **Claude Code·Codex 연결**과 **로그인할 때 열기**를 켤 수 있습니다. 나중에는 메뉴바 🏘 메뉴에서 바꿉니다.

연결은 `~/.claude/settings.json`에 훅을 추가합니다. 다른 훅과 설정은 그대로 두고, 처음 한 번 `settings.json.bak-agentvillage` 백업을 남깁니다.
훅은 앱 안의 작은 도우미 `village-hook`을 부릅니다. 도우미는 이벤트 이름, 세션, 작업 폴더, 도구 이름, 요청 첫 줄(최대 120자), 알림 문구 첫 줄(최대 200자), 창을 찾기 위한 터미널 장치 이름과 앱 정보(프로세스 번호, 번들 ID), git 커밋을 했는지 여부만 골라
`~/Library/Application Support/AgentVillage/events.jsonl`(본인만 읽기 가능)에 한 줄로 남기고, 코드·명령 결과는 저장하지 않습니다.
마을은 읽은 기록을 지웁니다. 앱이 꺼져 있으면 요청이나 폴더 이름은 남기지 않고, 다시 켰을 때 성벽에 쌓을 커밋 사실만 남깁니다.
앱이 꺼져 있거나 지워져도 에이전트 동작에는 영향이 없습니다.
앱을 옮기면 다음 실행 때 훅 경로를 스스로 고칩니다.
터미널에서는 `AgentVillage.app/Contents/MacOS/AgentVillage --install-hooks [claude|codex|all]` / `--uninstall-hooks`. Homebrew로 지우면 훅도 함께 빠집니다.

## 업데이트

앱이 하루에 한 번 새 버전을 확인하고, 있으면 설치할지 묻습니다. 메뉴바 🏘 메뉴의 **업데이트 확인…** 으로 바로 확인할 수 있고, **자동으로 업데이트 확인**을 끄면 자동 확인을 멈춥니다.
업데이트는 [Sparkle](https://sparkle-project.org)로 GitHub Releases에서 받으며, 서명이 맞을 때만 설치합니다.

0.1.0에는 이 기능이 없어 한 번은 직접 올려야 합니다. `brew update && brew upgrade --cask agent-village`를 실행하거나 최신 dmg로 앱을 바꿉니다.

## 배포

1. 개인 Apple Developer 계정에서 **Developer ID Application** 인증서를 발급합니다.
2. 로컬: `xcrun notarytool store-credentials agentvillage` 후 `VERSION=0.1.1 NOTARY_PROFILE=agentvillage scripts/release.sh`. 업데이트 서명에는 로그인 키체인의 Sparkle 비밀 키를 씁니다. `build/`에 생긴 dmg와 `appcast.xml`을 **둘 다** GitHub Release에 올립니다. `appcast.xml`이 빠지면 설치된 앱이 업데이트를 확인하지 못합니다.
3. CI: 저장소 Secrets에 `DEVELOPER_ID_P12`(base64), `DEVELOPER_ID_P12_PASSWORD`, `NOTARY_KEY`(App Store Connect API .p8, base64), `NOTARY_KEY_ID`, `NOTARY_ISSUER`, `SPARKLE_KEY`(Sparkle의 `generate_keys -x 파일`로 내보낸 비밀 키)를 넣고, 저장소 변수 `CI_RELEASE=true`를 켠 뒤 `v*` 태그를 push합니다. 변수가 없으면 워크플로는 건너뜁니다.
4. Release 요약에 나온 sha256으로 `packaging/agent-village.rb`를 tap의 `Casks/`에 반영합니다.

## 개발

```sh
swift build
.build/debug/AgentVillage --demo                     # 가짜 에이전트와 화물선
.build/debug/AgentVillage --demo --bg --hour 22 --month 4 --snapshot /tmp/v.png --snap-delay 8
```

옵션: `--demo`, `--hour H`, `--month M`, `--bg`(하늘색 배경), `--snapshot 경로`, `--snap-delay 초`, `--no-harbor`, `--no-persist`, `--away-after 초`, `--remind-after 초`(승인 대기 알림까지), `--hover-test`(커서 멈춤과 클릭 흉내), `--simulate-away 시작,끝`(실행 뒤 초), `--quiet`(실제 이벤트 무시), `--fps N`, `--vsync`, `--paused` (측정용. 환경 변수 `AGENTVILLAGE_FPS_LOG=1` 프레임 수, `AGENTVILLAGE_EVENT_LOG=1` 받은 이벤트, `AGENTVILLAGE_DATA_DIR` 데이터 폴더). 홍보 촬영: `--promo`(Claude·Codex·대화 앱 섞인 데모, 비 없음), `--stage 0~4`(자란 마을로 시작), `--commits N`(커밋 N개만큼 쌓은 성벽으로 시작), `--build-wall 시작초,간격초`(커밋을 이어서 해 성벽 완성), `--record 폴더 --record-secs 초 --record-fps 장`(프레임 PNG 연속 저장)
