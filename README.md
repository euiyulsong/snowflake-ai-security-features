# Snowflake AI Security Features

AI Security Engineer 관점에서 Snowflake에서 쓸만한 보안·거버넌스 기능을 정리한 노트입니다.

- 조사 기준일: 2026-12-23
- 조사 방법: 공식 문서·릴리스 노트·블로그 검색 결과 요약 (WebSearch). 각 기능 상태(GA/Preview)는 **반드시 공식 문서에서 재확인**하세요. 검색 결과 간 날짜·상태가 서로 맞지 않는 항목이 있어 아래에 "미검증"으로 표시했습니다.

## 한눈에 보기

| 영역 | 기능 | 한 줄 요약 | 보고된 상태 |
|---|---|---|---|
| LLM 입력/출력 보호 | Cortex AI Guardrails | prompt injection / jailbreak 런타임 방어 | GA (2026-05-14, Cortex Agents·CoWork) |
| 에이전트 거버넌스 | Cortex AI Gateway | MCP 도구 호출 검증, 비용 한도, 감사 | 출시 (2026-07-28), 일부 Preview |
| 에이전트 신원 | Agent Identity | 에이전트 활동 가시성, Account Usage 감사 뷰 | GA (출처별 상이, 확인 필요) |
| 보안 관측 | Trust Center AI Security | AI 워크로드 보안 모니터링, 스캐너 패키지 | GA (2026-08-03) |
| 보안 관측 | AI Agents Inventory | Cortex Agent 목록·카테고리 분류 | Preview |
| 데이터 보호 | AI_REDACT | 비정형 텍스트 PII 마스킹 | GA (2025-12-08) |
| 접근 제어 | USE AI FUNCTIONS 권한 | AI 함수 사용 권한을 계정 단위로 관리 | 2026-02-20 공개 |
| 접근 제어 | Cortex AI Functions 모델 RBAC | 모델 단위 접근 제어 확대 | 2026-02 롤아웃 |
| 데이터 유출 방지 | Data Exfiltration Policy | 에이전트 데이터 유출 정책 | 미검증 (Preview로 보도됨) |

---

## 1. Cortex AI Guardrails

- **무엇을 하나:** Cortex Agents, Snowflake CoWork 등에서 prompt injection과 jailbreak를 런타임에 막습니다. 에이전트 오케스트레이션 계층에서 도구(tool) 응답을 모델에 전달하기 전에 검사하는 구조로 설명됩니다.
- **방어 구성:** 설정 없이 켜지는 기본 방어(간접 공격, 알려진 주입 패턴)와 문맥 기반 추가 검사의 2단 구조입니다.
- **모드:**
  - `BLOCK` (기본값): 탐지 시 차단
  - `LOG`: 탐지만 기록하고 동작하지 않음 → 도입 초기 오탐 평가용으로 적합
- **설정:** ACCOUNTADMIN이 계정 파라미터 `AI_SETTINGS`로 설정
- **모니터링:** `SNOWFLAKE.ACCOUNT_USAGE.CORTEX_AI_GUARDRAILS_USAGE_HISTORY` 뷰에서 탐지 내역 조회
- **비용/요건:** 스캔한 토큰 기준 크레딧 과금, cross-region inference 필요 (공식 문서 기준). Enterprise 에디션 이상이라는 출처도 있음 → 확인 필요.
- **AI 보안 관점 포인트:** 에이전트가 외부 문서·웹·DB 결과를 읽을 때 간접 prompt injection이 가장 현실적인 위협이므로, 이 기능을 먼저 `LOG`로 켜서 탐지 샘플을 보고 `BLOCK`으로 전환하는 순서를 권장.

참고: https://docs.snowflake.com/en/user-guide/snowflake-cortex/cortex-ai-guardrails
릴리스 노트(GA): https://docs.snowflake.com/release-notes/2026/other/2026-05-14-cortex-ai-guardrails-si-cortex-agents

## 2. Cortex AI Gateway

- **무엇을 하나:** 에이전트가 모델·데이터·도구에 접근하는 경로를 중앙에서 통제하는 MCP 게이트웨이입니다.
  - MCP 도구 호출을 실행 전에 검증하고, 기존 Snowflake 접근 정책(역할·권한)을 그대로 적용
  - 100개 이상의 MCP 서버 지원 (제품 페이지 기준)
  - 모델 호출과 추론 단계를 서버 측 관측 계층에 기록
  - AI 비용 귀속 및 near real-time 예산 한도 강제
- **배경:** 2026년 5월 Natoma 인수를 바탕으로 한 제품으로 보도됨.
- **주의:** 출처에 따라 Tools 기능이 Public Preview, Access governance·sprawl control이 Private Preview 등으로 상태가 다르게 나옴 → 확인 필요.
- **AI 보안 관점 포인트:** 에이전트별 도구 사용 감사 로그, 과도한 권한(admin 수준 에이전트) 통제, 비용 폭주 방지를 한 곳에서 다룰 수 있다는 점이 핵심.

참고: https://www.snowflake.com/en/product/features/cortex-ai-gateway/
발표 블로그: https://www.snowflake.com/en/blog/enterprise-ai-security-agentic-mcp-governance/

## 3. Agent Identity

- 에이전트를 별도 신원(identity)으로 추적해 누가/무엇을 했는지 감사 가능하게 함.
- Account Usage 뷰에 에이전트 신원 추적 항목이 추가됐다고 보도됨.
- 외부 IdP·비밀관리 연동 파트너: 1Password, Aembit, Linx Security, SailPoint, Saviynt (Okta 예정으로 보도).
- **상태:** 출처마다 GA/Preview가 다르게 보고됨 → 확인 필요.

## 4. Trust Center — AI Security 탭 & 스캐너 패키지

- **무엇을 하나:** Cortex Agents, Snowflake CoWork, Cortex Code 등 AI 워크로드의 보안 상태를 한 화면에서 보는 시작점.
- **활성화:** Trust Center의 *Manage scanners* 탭에서 AI Security 스캐너 패키지를 켬. `SNOWFLAKE.TRUST_CENTER_ADMIN` 애플리케이션 롤 필요.
- **자동 활성화 주의:** 명시적으로 끈 적이 없으면 Snowflake가 자동으로 켜며, 서버리스 컴퓨트 비용이 발생함 → 비용 정책상 명시 결정 권장.
- **상태:** AI Security 스캐너 패키지·탭 GA (2026-08-03 릴리스 노트).

참고: https://docs.snowflake.com/en/user-guide/trust-center/overview
릴리스 노트: https://docs.snowflake.com/release-notes/2026/other/2026-08-03-trust-center-ai-security-ga

### 4-1. AI Agents Inventory (Preview)

- Trust Center AI Security 탭 안에서 계정의 Cortex Agent 목록을 카테고리 필터와 함께 조회.
- 컬럼: Name, Owner, Database, Schema, Categories, Created.
- **주의:** Trust Center 개요에는 MCP 서버 인벤토리도 언급되지만, 인벤토리 문서에는 Cortex Agents만 나옴 → MCP 커버리지는 미검증.
- 릴리스 노트: https://docs.snowflake.com/release-notes/2026/other/2026-08-03-trust-center-ai-agents-inventory-preview

## 5. AI_REDACT — PII 마스킹 (비정형 텍스트)

- **무엇을 하나:** LLM으로 텍스트에서 PII를 찾아 플레이스홀더로 치환. 통화 녹취, 티켓, 문서, 로그 텍스트 등에 적합.
- **타임라인:** Preview 2025-11-07 → GA 2025-12-08
- **detect 모드:** 특정 엔티티는 남기고 나머지만 마스킹하는 선택적 마스킹 지원 (예: 상담사 이름은 유지).
- **한계:**
  - AI 모델 기반이라 누락 가능 → 결과 검토 필요
  - 13개 고정 카테고리 밖의 식별자(의료기록번호, 회원번호, 계좌번호 등)는 탐지되지 않을 수 있음
  - 정형 컬럼에는 마스킹 정책 + 데이터 분류가 더 적합 (Snowflake 쿡북 권장)
- **권한:** `SNOWFLAKE.CORTEX_USER` 데이터베이스 롤 필요
- **비용:** 입출력 토큰 기준 (Cortex AI Functions 공통)

참고: https://docs.snowflake.com/en/sql-reference/functions/ai_redact
가이드: https://docs.snowflake.com/en/user-guide/snowflake-cortex/redact-pii
쿡북: https://docs.snowflake.com/developer-guide/cortex-ai-cookbook/pii-redaction

## 6. 접근 제어: USE AI FUNCTIONS 권한 & 모델 RBAC

- **USE AI FUNCTIONS (2026-02-20):** 계정 권한으로 어떤 역할이 Cortex AI 함수를 쓸 수 있는지 통제.
- **모델 RBAC (2026-02 BCR 번들):** 더 많은 AI 함수가 모델 단위 접근 제어 대상이 됨 → 역할별로 허용 모델을 분리 가능.
- **보안 관점:** "모든 사용자가 아무 모델이나 호출"하는 기본 상태를 막고 최소 권한으로 시작하는 용도.

참고: https://docs.snowflake.com/en/release-notes/2026/other/2026-02-20-use-ai-functions-privilege
참고: https://docs.snowflake.com/release-notes/bcr-bundles/2026_02/bcr-2220

## 7. 미검증 / 추가 조사 필요

| 항목 | 내용 | 상태 |
|---|---|---|
| Data Exfiltration Policy | 에이전트 데이터 유출 방지 정책 | 제3자 요약에서만 Preview로 언급, 공식 출처 확인 못함 |
| Cortex Guard | prompt injection ML 탐지 (Guardrails 이전 명칭으로 보임) | 명칭·상태 불일치, 확인 필요 |
| Multi-Party Authorization | 민감 작업 다자 승인 | 제3자 요약에서만 언급 |
| Connected Audit Access / External Engine Access Management | 외부 감사·엔진 접근 관리 | Private Preview로 언급, 미검증 |
| 스크린샷 관련 보안 기능 | 요청 내용 중 "screenshot" 항목 | 어떤 기능을 뜻하는지 특정 못함 |
| 마스킹 정책 / 행 접근 정책 / 태그 기반 분류 | Horizon 거버넌스 기본 기능 | 이번 조사에서 상세 확인 안 함 |

## 8. 다음 단계 제안

1. 계정에서 `AI_SETTINGS` 현재 값과 Guardrails 모드 확인 → `LOG`로 시작
2. Trust Center에서 AI Security 스캐너 패키지 활성 여부 확인 (자동 활성화 비용 점검)
3. `CORTEX_AI_GUARDRAILS_USAGE_HISTORY`, Agent Identity 관련 Account Usage 뷰를 SIEM에 연동
4. 에이전트 역할의 권한을 `USE AI FUNCTIONS`·모델 RBAC로 최소화
5. 미검증 항목은 공식 문서·릴리스 노트에서 상태 확인 후 이 README 갱신

---

*이 문서는 검색 결과 요약을 바탕으로 작성되었으며, 기능 상태와 날짜는 변동될 수 있습니다. 실제 도입 전 공식 문서를 확인하세요.*
