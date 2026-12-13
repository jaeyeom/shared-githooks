# Hooks 레퍼런스

이 문서는 shared-githooks에서 제공하는 모든 hook의 동작, 조건, 설정 방법을
상세히 설명합니다.

## 개요

| Hook 타입     | 스크립트 수 | 실행 방식                 |
| ------------- | ----------- | ------------------------- |
| pre-commit    | 10          | 병렬 (`checks/` 디렉토리) |
| pre-push      | 5           | 병렬 (`checks/` 디렉토리) |
| commit-msg    | 3           | 병렬 (`checks/` 디렉토리) |
| post-checkout | 1           | 순차 (최상위)             |

모든 hook 스크립트는 `set -euo pipefail`로 시작하며, 의존 도구가 없을 경우
조용히 건너뜁니다.

---

## Pre-commit Hooks

커밋 전에 실행되는 빠른 스테이징 파일 및 경량 검사 hook들입니다.
`.githooks/pre-commit/checks/` 디렉토리에 위치하여 **병렬로** 실행됩니다.

### check-large-files.sh — 대용량 파일 검사

스테이징된 파일이 크기 임계값을 초과하는지 검사합니다.

**기본 제한:** 1 MB (1048576 바이트)

**설정 방법:**

```bash
git config hooks.maxfilesize <bytes>
```

**동작 방식:**

- 스테이징된 모든 파일(Added/Changed/Modified)의 크기를 확인
- 임계값 초과 시 파일명과 크기를 표시하고 커밋을 중단
- 항상 실행됨 (건너뛰는 조건 없음)

---

### check-whitespace.sh — 공백 오류 검사

trailing whitespace, space-before-tab 등 공백 관련 오류를 검출합니다.

**동작 방식:**

- `git diff-index --check --cached`를 사용하여 스테이징된 변경사항 검사
- 언어별 포매터가 처리하는 파일은 제외
- `.gitattributes`에서 `binary`, `-text`, `eol=crlf`로 지정된 파일도 제외

**제외 파일 확장자:**

- `.go` — gofmt가 처리
- `.py` — black/ruff 등이 처리
- `.proto` — clang-format이 처리
- `.bzl`, `BUILD`, `BUILD.bazel`, `WORKSPACE` — buildifier가 처리

**`.gitattributes`를 통한 파일별 제외:**

줄 끝 또는 trailing whitespace를 그대로 유지해야 하는 파일(HTTP 픽스처,
골든 테스트 데이터, Windows 배치 스크립트 등)에 대해 검사를 건너뛰려면
`.gitattributes`에 표시하세요:

```gitattributes
# HTTP 요청/응답 픽스처는 CRLF 줄 끝이 필요
*.http        text eol=crlf
testdata/**   text eol=crlf

# 바이너리 블롭은 텍스트 검사 전혀 안 함
*.png         binary
*.bin         -text
```

`binary`, `-text`, `eol=crlf` 중 하나에 해당하는 파일은 이 훅에서 건너뜁니다.

---

### check-i18n-sync.sh — i18n 문서 동기화

다국어 문서 파일이 스테이징될 때 모든 언어 변형이 함께 스테이징되도록
보장합니다.

**옵트인:** 이 hook은 기본적으로 비활성화되어 있습니다.

```bash
git config hooks.i18nsync true
```

**언어 감지:**

- 추적되는 `README.<lang>.md` 파일에서 언어를 자동 감지
- `README.<lang>.md` 파일이 없으면 아무 작업도 하지 않음

**추적 파일 그룹:**

- `README.md` ↔ `README.<lang>.md` (모든 변형이 함께 스테이징되어야 함)
- `docs/*.md` ↔ `docs/<lang>/*.md` (번역 대응 파일이 존재할 때만 적용)

**건너뛰는 조건:**

- `hooks.i18nsync`가 `true`로 설정되지 않음 (기본값)
- 저장소에 `README.<lang>.md` 파일이 추적되지 않음
- `docs/` 파일에 번역 대응 파일이 없음

---

### check-non-ascii.sh — 비ASCII 파일명 검사

새로 추가되는 파일의 이름에 비ASCII 문자가 포함되어 있는지 검사합니다.
크로스 플랫폼 호환성을 위한 검사입니다.

**비활성화 방법:**

```bash
git config hooks.allownonascii true
```

---

### lint-shell.sh — 셸 스크립트 린트

스테이징된 `.sh` 파일에 대해 `shellcheck`를 실행합니다.

**동작 조건:**

- `shellcheck` 명령이 설치되어 있음
- 스테이징된 `.sh` 파일이 존재 (Added/Changed/Modified)

**건너뛰는 조건:**

- `shellcheck`가 설치되지 않음 (경고 메시지 출력)
- 스테이징된 `.sh` 파일이 없음
- Makefile의 `check` 타겟에서 이미 `shellcheck`를 실행하는 경우 (중복 방지)

---

### lint-org.sh — Org-mode 린트

스테이징된 `.org` 파일에 대해 `org-lint`를 실행합니다.

**동작 조건:**

- `org-lint` 명령이 설치되어 있음
- 스테이징된 `.org` 파일이 존재 (Added/Changed/Modified)

**건너뛰는 조건:**

- `org-lint`가 설치되지 않음 (조용히 건너뜀)
- 스테이징된 `.org` 파일이 없음

---

### lint-gitleaks.sh — 시크릿 검사

`gitleaks git --pre-commit --staged --redact`로 스테이징된 변경에서 시크릿(API 키,
토큰, 개인 키)을 검사합니다. 커밋되는 줄만 검사하므로 빠르고, 과거 히스토리를
다시 지적하지 않습니다. gitleaks는 저장소의 `.gitleaks.toml`과 `.gitleaksignore`를
자동으로 읽습니다.

**기본 활성화.** 비활성화하려면:

```bash
git config hooks.gitleaks false
```

**활성화 조건:**

- `gitleaks`가 설치되어 있음

**건너뛰는 조건:**

- `gitleaks`가 설치되지 않음 (경고 메시지 출력)
- `hooks.gitleaks`가 `false`로 설정됨

**Makefile 중복 방지 없음:** gitleaks를 실행하는 `make check` 타겟은 커밋된
히스토리를 검사하며 스테이징된 내용은 보지 못하므로, Makefile이 gitleaks를
언급해도 이 훅은 실행됩니다.

**오탐:** 해당 결과의 fingerprint(`<commit>:<path>:<rule>:<line>`, 스테이징된
변경은 `<path>:<rule>:<line>`)를 `.gitleaksignore`에 추가합니다. 실제 자격 증명은
무시하지 말고 교체하세요.

---

### check-workflow-actions.sh — 오래된 GitHub Actions 검출

스테이징된 `.github/workflows/*.yml`/`*.yaml` 파일에서 알려진 액션이
하드코딩된 최소 메이저 버전보다 낮은 경우, 또는 `golangci/golangci-lint-action`이
`version:` 입력으로 `golangci-lint v1`을 고정한 경우 커밋을 거부합니다.
새로 생성된 워크플로는 종종 오래된 태그(`@v3`, `version: v1.x`)로 기본
설정되는데, 이 hook이 커밋 시점에 잡아냅니다.

**기본 활성화.** 비활성화 방법:

```bash
git config hooks.checkactions false
```

**동작 조건:**

- 스테이징된 파일 중 `.github/workflows/*.{yml,yaml}`이 하나 이상 존재

**건너뛰는 조건:**

- 스테이징된 워크플로 파일이 없음
- `hooks.checkactions`가 `false`로 설정됨
- `uses:` 참조가 SHA(`@abc123...`) 또는 브랜치(`@main`)로 고정됨
- 최소 버전 표에 없는 액션 (알려지지 않은 액션은 무시)

**강제되는 최소 메이저 버전:**

| 액션                            | 최소 |
| ------------------------------- | ---- |
| `actions/checkout`              | v4   |
| `actions/setup-go`              | v5   |
| `actions/setup-node`            | v4   |
| `actions/setup-python`          | v5   |
| `actions/setup-java`            | v4   |
| `actions/setup-dotnet`          | v4   |
| `actions/cache`                 | v4   |
| `actions/upload-artifact`       | v4   |
| `actions/download-artifact`     | v4   |
| `actions/configure-pages`       | v5   |
| `actions/deploy-pages`          | v4   |
| `actions/upload-pages-artifact` | v3   |
| `golangci/golangci-lint-action` | v6   |
| `docker/build-push-action`      | v6   |
| `docker/login-action`           | v3   |
| `docker/setup-buildx-action`    | v3   |
| `docker/setup-qemu-action`      | v3   |
| `docker/metadata-action`        | v5   |
| `codecov/codecov-action`        | v4   |
| `softprops/action-gh-release`   | v2   |
| `github/codeql-action`          | v3   |

**golangci-lint 바이너리 버전:** `golangci/golangci-lint-action` 스텝
내부의 `version:` 입력은 v2 이상으로 해석되어야 합니다. v1.x 고정은
golangci-lint v2가 호환성을 깨는 설정 변경을 도입했기 때문에 거부됩니다.

최소 버전을 올리려면 `check-workflow-actions.sh`의 `MIN_MAJOR`를 수정하세요.

---

### check-git-config.sh — 로컬 Git 설정 시크릿 검출

스테이징된 파일이나 커밋 히스토리만 검사하는 시크릿 스캐너가 놓치기 쉬운
로컬 Git 설정(`git config --local --list -z` 및 `extensions.worktreeConfig`가
`true`일 때 `git config --worktree --list -z`)에서 민감한 정보를 검사합니다.

**기본적으로 활성화됩니다.** 비활성화하려면:

```bash
git config hooks.checkgitconfig false
```

**검출 대상:**

- `remote.*.url`, `remote.*.pushurl`, `http.proxy`, `remote.*.proxy`,
  `url.<base>.(push)?insteadOf`의 **URL 내 자격 증명** (`https?://[^/@]+@`,
  `git@...` 및 `ssh://...` 같은 SSH/SCP URL은 무시)
- `http.extraheader` 및 `http.*.extraheader`의 **인증 헤더**
  (`Authorization:` 및 `Proxy-Authorization:`, 대소문자 구분 없음)
- 로컬 설정 값의 **일반적인 시크릿/토큰 패턴** (`gh[pousr]_`,
  `github_pat_`, `AKIA`/`ASIA`, `glpat-`, `xox[baprs]-`, `sk-...`, PEM
  개인 키 헤더; 브랜치 이름 오탐을 방지하기 위해 토큰 접두사는
  비단어/비하이픈 경계에 고정되며 `branch.*.merge`, `remote.*.fetch`,
  `remote.*.push` 같은 Git ref/refspec 키는 건너뜁니다)

**안전한 출력:** 설정 값은 절대 출력되지 않으며, 보고되는 설정 키의
하위 섹션에 포함된 `https?://[^/@]+@` 사용자 정보도 마스킹됩니다
(`https://***@`).

---

### check-envrc.sh — direnv 시크릿 분리 정책

`.envrc`, `.envrc.local`, `.envrc.user`에는 시크릿을 두지 않아 AI 에이전트가
안전하게 읽을 수 있도록 하고, 실제 시크릿은 `.envrc.secrets`(gitignore되며
절대 커밋되지 않음)에만 보관하는 3계층 구성을 강제합니다.

**기본적으로 활성화됩니다.** 비활성화하려면:

```bash
git config hooks.checkenvrc false
```

**검사 항목:**

- **스테이징 금지:** `.envrc.secrets`가 스테이징된 커밋을 거부
- **gitignore 확인:** `.envrc.secrets`가 존재하지만 gitignore되지 않았거나
  추적 중인 경우 실패
- **시크릿 없는 `.envrc` / `.envrc.local` / `.envrc.user`:** 추적 및
  미추적/gitignore된 파일에서 URL 내 자격 증명(`https?://[^/@]+@`), 일반적인
  시크릿/토큰 패턴, 민감한 변수명(`*_SECRET`, `*_TOKEN`, `*_PASSWORD`,
  `*_API_KEY` 등)에 대한 리터럴 할당을 검사합니다. `$(op read ...)`나
  `$(gh auth token)` 같은 동적 조회, 변수 확장(`${VAR}`), 빈 값은 허용됩니다.

**안전한 출력:** 시크릿 값은 절대 출력되지 않으며 파일 경로, 줄 번호, 사유
또는 변수명만 출력됩니다.

---

## Pre-push Hooks

푸시 전에 실행되는 저장소 전체 빌드·테스트·린트 hook들입니다.
`.githooks/pre-push/checks/` 디렉토리에 위치하여 **병렬로** 실행됩니다.

### check.sh — Makefile 기반 검사

프로젝트의 Makefile에 `check` 타겟이 있으면 `make -j check`을 실행합니다.

**동작 조건:**

- 프로젝트 루트에 `Makefile`이 존재
- Makefile에 `check:` 타겟이 정의되어 있음

**건너뛰는 조건:**

- `Makefile`이 없음
- `check:` 타겟이 없음

**실행 명령:** `make -j check` (병렬 빌드)

---

### lint-go.sh — Go 린트

Go 프로젝트에서 `golangci-lint`를 실행합니다.

**동작 조건:**

- 프로젝트 루트에 `.golangci.yml`이 존재
- `golangci-lint` 명령이 설치되어 있음

**건너뛰는 조건:**

- `.golangci.yml`이 없음
- `golangci-lint`가 설치되지 않음 (경고 메시지 출력)
- Makefile의 `check` 타겟에서 이미 `golangci-lint`를 실행하는 경우 (중복 방지)

**참고:** `GOPACKAGESDRIVER` 환경변수를 해제하여 깨끗한 실행 환경을
보장합니다.

---

### lint-python.sh — Python 린트

Python 프로젝트에서 `ruff check`과 `ruff format --check`을 실행합니다.

**동작 조건:**

- `ruff.toml`, `.ruff.toml`, 또는 `pyproject.toml`에 `[tool.ruff]` 섹션이 존재
- `ruff` 명령이 설치되어 있음

**건너뛰는 조건:**

- ruff 설정 파일이 없음
- `ruff`가 설치되지 않음 (경고 메시지 출력)
- Makefile의 `check` 타겟에서 이미 `ruff`를 실행하는 경우 (중복 방지)
- Bazel 프로젝트에서 `@multitool//tools/ruff`로 ruff를 관리하는 경우

---

### lint-semgrep.sh — Semgrep 정적 분석

Semgrep 설정이 있는 프로젝트에서 `semgrep scan`을 실행합니다.

**기본 활성화.** 비활성화하려면:

```bash
git config hooks.semgrep false
```

**동작 조건:**

- `.semgrep.yml`, `.semgrep.yaml`, 또는 `.semgrep/` 디렉토리가 존재
- `semgrep` 명령이 설치되어 있음

**건너뛰는 조건:**

- `hooks.semgrep`가 `false`로 설정됨
- Semgrep 설정 파일/디렉토리가 없음
- `semgrep`가 설치되지 않음 (경고 메시지 출력)
- Makefile의 `check` 타겟에서 이미 `semgrep`를 실행하는 경우 (중복 방지)
- Bazel 프로젝트가 `BUILD`/`BUILD.bazel`/`*.bzl`/`MODULE.bazel`/`WORKSPACE`에서 이미 semgrep을 관리하는 경우 (예: `semgrep_test`, `@multitool//tools/semgrep`, 또는 `.semgrep.yml` 참조)

---

### test-bazel.sh — Bazel 테스트

Bazel 프로젝트에서 변경에 영향받는 테스트를 실행합니다.

**동작 조건:**

- 프로젝트 루트에 `BUILD` 또는 `BUILD.bazel`이 존재
- `bazel` 명령이 설치되어 있음

**건너뛰는 조건:**

- `BUILD`/`BUILD.bazel`이 없음
- `bazel`이 설치되지 않음 (경고 메시지 출력)
- Makefile의 `check` 타겟에서 이미 `bazel test`를 실행하는 경우 (중복 방지)

**스마트 테스트 선택:**

- `bazel-affected-tests` 바이너리가 있으면 변경에 영향받는 테스트만 선택적 실행
- 없으면 `bazel test //...:all`로 전체 테스트 실행

**포맷 테스트 특별 처리:**

- `//tools/format:` 테스트가 실패하면 자동으로 `bazel run //:format`을
  실행하여 코드를 포맷팅한 뒤 푸시를 중단
- 개발자가 포맷팅된 코드를 확인하고 커밋한 후 다시 푸시 가능

**플랫폼 제한:**

- macOS(Darwin)에서는 포맷 테스트 외의 테스트를 건너뜀

---

## Commit-msg Hooks

커밋 메시지의 품질과 정책을 검증하는 hook들입니다.
`.githooks/commit-msg/checks/` 디렉토리에 위치하여 **병렬로** 실행됩니다.

### check-subject-length.sh — 제목 길이 제한

커밋 메시지의 첫 번째 줄(제목)이 72자를 초과하지 않도록 강제합니다.

**규칙:** 제목 줄 <= 72자

---

### check-co-authored-by.sh — Co-Authored-By 거부

커밋 메시지에 `Co-Authored-By:` 줄이 포함되어 있으면 커밋을 거부합니다.

**검사 패턴:** `^Co-Authored-By:`

---

### check-generated-comment.sh — AI 생성 마커 거부

커밋 메시지에 `Generated with ` 문자열이 포함되어 있으면 커밋을 거부합니다.
AI 도구가 자동으로 추가하는 생성 마커를 제거하도록 유도합니다.

**검사 패턴:** `Generated with `

## Post-checkout Hooks

`git checkout` 시 및 `git worktree add` 이후에 실행되는 hooks입니다.
`.githooks/post-checkout/` 최상위에 위치하며 **순차적으로** 실행됩니다.

### seed-worktree.sh — Worktree 파일 시딩

추적되지 않거나 gitignore된 개인 파일(`.env`, `.bazelrc.user` 등)을 메인 작업
트리에서 복사하거나 심볼릭 링크로 새로 만든 연결 worktree에 시딩합니다.
매니페스트로 구동되어 나열한 파일만 시딩하며, gitignore된 모든 파일(빌드
산출물, 캐시, 시크릿 등)을 무턱대고 쓸어 담지 않습니다.

**기본 크기 상한:** 1 MB (1048576 바이트)

**설정:**

```bash
git config hooks.worktreeseedmaxsize <bytes>
```

**작동 시점:** 새 _연결_ worktree로의 새로운 체크아웃에서만 작동합니다. hook은
`$1=old-HEAD $2=new-HEAD $3=flag`를 받으며 다음 조건을 모두 만족할 때만
실행됩니다:

- `$3` == `1` (파일 체크아웃이 아닌 브랜치 체크아웃), **그리고**
- `$1`이 널 OID (제자리 브랜치 전환이 아닌 새로운 체크아웃), **그리고**
- `git rev-parse --absolute-git-dir`가 해석된 `--git-common-dir`와 다름
  (연결 worktree이며, 메인 트리의 새 클론도 이로써 제외됨), **그리고**
- `git rev-parse --show-superproject-working-tree`가 비어 있음 (서브모듈 아님).

**매니페스트 형식** — 한 줄에 하나의 항목, `mode` 다음에 경로나 글롭; 빈 줄과
`#` 주석은 무시됩니다:

```
# mode  path-or-glob
copy    .env
link    .bazelrc.user
copy    config/*.local.yaml
```

- `copy` — worktree마다 독립적인 시드 (예: worktree마다 값을 다르게 하고 싶은
  `.env`).
- `link` — 메인 트리 파일로 향하는 심볼릭 링크로, 모든 worktree가 단일 소스를
  공유 (예: `.bazelrc.user`).

**매니페스트 위치** (둘 다 계층화되며, 충돌 시 개인용이 우선):

- `<main-tree>/.git/worktree-seed` — 개인용, 추적 안 됨 (권장).
- `<main-tree>/.worktree-seed` — 커밋된 팀 공통 기본값.

**동작:**

- 메인 트리에 존재하면서 새 worktree에는 없는 항목만 시딩 (멱등적, 덮어쓰지
  않음)
- 글롭은 메인 트리 기준으로 확장
- 심볼릭 링크 소스, 디렉토리, 크기 상한 초과 파일은 건너뜀
- 메인 작업 트리는 `git worktree list --porcelain`의 첫 항목으로 해석

**주의사항:**

- hook이 활성화되어 있어야 작동; CI 및 기타 hook 없는 체크아웃에는 아무것도
  적용되지 않음 (CI는 worktree를 만들지 않으므로 문제없음)
- `git worktree add --no-checkout`는 `post-checkout`을 발동시키지 않음
