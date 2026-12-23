# Snowflake AI Security Features

AI Security Engineer 관점에서 Snowflake의 **AI 보안 기능**과 **일반 데이터 보안·거버넌스 기능**을 정리한 노트입니다.

- 조사 기준일: 2026-12-23
- 조사 방법: 공식 문서·릴리스 노트·블로그 검색 결과 요약 (WebSearch). 기능 상태(GA/Preview)와 날짜는 출처마다 다른 경우가 있어 **도입 전 공식 문서에서 재확인**하세요. 확인이 안 된 항목은 "미검증"으로 표시했습니다.
- 그림은 전부 **개념도**입니다. Snowflake 실제 UI 캡처가 아니므로 화면 모양은 실제와 다를 수 있습니다. (실제 스크린샷 추가 방법은 [부록](#부록-실제-스크린샷-넣는-방법) 참고)

## 목차

- [전체 그림으로 보기](#전체-그림으로-보기)
- [한눈에 보기 표](#한눈에-보기-표)
- [Part I. AI 보안 기능](#part-i-ai-보안-기능)
- [Part II. 일반 데이터 보안·거버넌스](#part-ii-일반-데이터-보안거버넌스)
- [Part III. SQL 쿼리 & 데이터 적재 예시](#part-iii-sql-쿼리--데이터-적재-예시)
- [미검증 / 추가 조사 필요](#미검증--추가-조사-필요)
- [다음 단계 제안](#다음-단계-제안)
- [부록: 실제 스크린샷 넣는 방법](#부록-실제-스크린샷-넣는-방법)

---

## 전체 그림으로 보기

![Snowflake AI 보안 한눈에 보기](images/01-overview.svg)

요청은 **게이트웨이 → 가드레일 → 모델/에이전트 → 데이터** 순서로 흐르고, 데이터에 닿을 때는 항상 **정책**(마스킹, 행 접근)이 적용됩니다. 모든 단계는 Access History나 Account Usage 뷰에 기록됩니다.

```mermaid
flowchart LR
    U[사용자 / 에이전트] --> G[Cortex AI Gateway<br/>MCP 도구 호출 검증]
    G --> R[AI Guardrails<br/>prompt injection 차단]
    R --> M[Cortex 모델 / 에이전트]
    M --> P{정책 검사}
    P -->|역할 허용| D[(데이터)]
    P -->|역할 불허| X[마스킹 / 행 제한]
    G -. 기록 .-> L[(Account Usage · Access History)]
    P -. 기록 .-> L
```

---

## 한눈에 보기 표

| 구분 | 기능 | 한 줄 요약 | 보고된 상태 |
|---|---|---|---|
| AI | Cortex AI Guardrails | prompt injection / jailbreak 런타임 방어 | GA (2026-05-14, Cortex Agents·CoWork) |
| AI | Cortex AI Gateway | MCP 도구 호출 검증, 비용 한도, 감사 | 출시 (2026-07-28), 일부 Preview |
| AI | Agent Identity | 에이전트 활동 가시성, Account Usage 감사 뷰 | GA (출처별 상이, 확인 필요) |
| AI | Trust Center AI Security | AI 워크로드 보안 모니터링, 스캐너 패키지 | GA (2026-08-03) |
| AI | AI Agents Inventory | Cortex Agent 목록·카테고리 분류 | Preview |
| AI | AI_REDACT | 비정형 텍스트 PII 마스킹 | GA (2025-12-08) |
| AI | USE AI FUNCTIONS 권한 | AI 함수 사용 권한을 계정 단위로 관리 | 2026-02-20 공개 |
| AI | Cortex AI Functions 모델 RBAC | 모델 단위 접근 제어 확대 | 2026-02 롤아웃 |
| 일반 | 태그 기반 마스킹·행 접근 (ABAC) | 태그 하나로 여러 테이블·컬럼 정책 일괄 적용 | 기능 문서 확인됨 |
| 일반 | 데이터 분류 (`SYSTEM$CLASSIFY`) | PII 컬럼 자동 탐지·태깅 | 문서·쿡북 확인됨 (문법 재확인) |
| 일반 | Access History · 컬럼 리니지 | 쿼리 단위 접근 감사, 데이터 흐름 추적 | 문서 확인됨 (보관 1년) |
| 일반 | 네트워크 정책 · Private Link | IP 허용/차단, 사설 네트워크 연결 | 문서 확인됨 |
| 일반 | Tri-Secret Secure (BYOK) | 고객 관리 키를 추가해 복호화 권한을 고객과 공유 | 문서 확인됨 |
| 일반 | Data Exfiltration Policy | 에이전트 데이터 유출 정책 | 미검증 |

---

## Part I. AI 보안 기능

### 1. Cortex AI Guardrails

![Guardrails 흐름](images/02-guardrails-flow.svg)

- **무엇을 하나:** Cortex Agents, Snowflake CoWork 등에서 prompt injection과 jailbreak를 런타임에 막습니다. 에이전트가 도구(tool)에서 받은 응답을 모델에 넘기기 전에 검사하는 구조로 설명됩니다.
- **방어 구성:** 설정 없이 켜지는 기본 방어(간접 공격, 알려진 주입 패턴)와 문맥 기반 추가 검사의 2단 구조입니다.
- **모드:**
  - `BLOCK` (기본값): 탐지 시 차단
  - `LOG`: 탐지만 기록하고 동작하지 않음 → 도입 초기 오탐 평가용
- **설정:** ACCOUNTADMIN이 계정 파라미터 `AI_SETTINGS`로 설정
- **모니터링:** `SNOWFLAKE.ACCOUNT_USAGE.CORTEX_AI_GUARDRAILS_USAGE_HISTORY` 뷰에서 탐지 내역 조회
- **비용/요건:** 스캔한 토큰 기준 크레딧 과금, cross-region inference 필요 (공식 문서 기준). Enterprise 에디션 이상이라는 출처도 있음 → 확인 필요.
- **AI 보안 관점:** 에이전트가 외부 문서·웹·DB 결과를 읽을 때 **간접 prompt injection**이 가장 현실적인 위협입니다. `LOG`로 먼저 켜서 탐지 샘플을 보고, 오탐이 적다는 확인 후 `BLOCK`으로 전환하는 순서를 권장합니다.

```sql
-- 예시: 가드레일 탐지 내역 조회 (컬럼명은 버전에 따라 다를 수 있음)
SELECT * FROM SNOWFLAKE.ACCOUNT_USAGE.CORTEX_AI_GUARDRAILS_USAGE_HISTORY
ORDER BY 1 DESC LIMIT 100;
```

참고: https://docs.snowflake.com/en/user-guide/snowflake-cortex/cortex-ai-guardrails
릴리스 노트(GA): https://docs.snowflake.com/release-notes/2026/other/2026-05-14-cortex-ai-guardrails-si-cortex-agents

### 2. Cortex AI Gateway

- **무엇을 하나:** 에이전트가 모델·데이터·도구에 접근하는 경로를 중앙에서 통제하는 MCP 게이트웨이입니다.
  - MCP 도구 호출을 실행 전에 검증하고, 기존 Snowflake 접근 정책(역할·권한)을 그대로 적용
  - 100개 이상의 MCP 서버 지원 (제품 페이지 기준)
  - 모델 호출과 추론 단계를 서버 측 관측 계층에 기록
  - AI 비용 귀속 및 near real-time 예산 한도 강제
- **배경:** 2026년 5월 Natoma 인수를 바탕으로 한 제품으로 보도됨.
- **주의:** 출처에 따라 Tools 기능이 Public Preview, Access governance·sprawl control이 Private Preview 등으로 상태가 다르게 나옴 → 확인 필요.
- **AI 보안 관점:** 에이전트별 도구 사용 감사 로그, 과도한 권한(admin 수준 에이전트) 통제, 비용 폭주 방지를 한 곳에서 다룰 수 있습니다.

참고: https://www.snowflake.com/en/product/features/cortex-ai-gateway/
발표 블로그: https://www.snowflake.com/en/blog/enterprise-ai-security-agentic-mcp-governance/

### 3. Agent Identity

- 에이전트를 별도 신원(identity)으로 추적해 누가/무엇을 했는지 감사할 수 있게 함.
- Account Usage 뷰에 에이전트 신원 추적 항목이 추가됐다고 보도됨.
- 외부 IdP·비밀관리 연동 파트너: 1Password, Aembit, Linx Security, SailPoint, Saviynt (Okta 예정으로 보도).
- **상태:** 출처마다 GA/Preview가 다르게 보고됨 → 확인 필요.

### 4. Trust Center — AI Security 탭 & 스캐너 패키지

- **무엇을 하나:** Cortex Agents, Snowflake CoWork, Cortex Code 등 AI 워크로드의 보안 상태를 한 화면에서 보는 시작점.
- **활성화:** Trust Center의 *Manage scanners* 탭에서 AI Security 스캐너 패키지를 켬. `SNOWFLAKE.TRUST_CENTER_ADMIN` 애플리케이션 롤 필요.
- **자동 활성화 주의:** 명시적으로 끈 적이 없으면 Snowflake가 자동으로 켜며, 서버리스 컴퓨트 비용이 발생함 → 비용 정책상 명시 결정 권장.
- **상태:** AI Security 스캐너 패키지·탭 GA (2026-08-03 릴리스 노트).

참고: https://docs.snowflake.com/en/user-guide/trust-center/overview
릴리스 노트: https://docs.snowflake.com/release-notes/2026/other/2026-08-03-trust-center-ai-security-ga

#### 4-1. AI Agents Inventory (Preview)

- Trust Center AI Security 탭 안에서 계정의 Cortex Agent 목록을 카테고리 필터와 함께 조회.
- 컬럼: Name, Owner, Database, Schema, Categories, Created.
- **주의:** Trust Center 개요에는 MCP 서버 인벤토리도 언급되지만, 인벤토리 문서에는 Cortex Agents만 나옴 → MCP 커버리지는 미검증.
- 릴리스 노트: https://docs.snowflake.com/release-notes/2026/other/2026-08-03-trust-center-ai-agents-inventory-preview

### 5. AI_REDACT — PII 마스킹 (비정형 텍스트)

- **무엇을 하나:** LLM으로 텍스트에서 PII를 찾아 플레이스홀더로 치환. 통화 녹취, 티켓, 문서, 로그 텍스트 등에 적합.
- **타임라인:** Preview 2025-11-07 → GA 2025-12-08
- **detect 모드:** 특정 엔티티는 남기고 나머지만 마스킹하는 선택적 마스킹 지원 (예: 상담사 이름은 유지).
- **한계:**
  - AI 모델 기반이라 누락 가능 → 결과 검토 필요
  - 13개 고정 카테고리 밖의 식별자(의료기록번호, 회원번호, 계좌번호 등)는 탐지되지 않을 수 있음
  - 정형 컬럼에는 마스킹 정책 + 데이터 분류가 더 적합 (Part II 참고)
- **권한:** `SNOWFLAKE.CORTEX_USER` 데이터베이스 롤 필요
- **비용:** 입출력 토큰 기준 (Cortex AI Functions 공통)

```sql
-- 예시: 텍스트의 PII를 플레이스홀더로 치환
SELECT AI_REDACT(ticket_text) AS redacted_text
FROM support_tickets
LIMIT 10;
```

참고: https://docs.snowflake.com/en/sql-reference/functions/ai_redact
가이드: https://docs.snowflake.com/en/user-guide/snowflake-cortex/redact-pii
쿡북: https://docs.snowflake.com/developer-guide/cortex-ai-cookbook/pii-redaction

### 6. 접근 제어: USE AI FUNCTIONS 권한 & 모델 RBAC

- **USE AI FUNCTIONS (2026-02-20):** 계정 권한으로 어떤 역할이 Cortex AI 함수를 쓸 수 있는지 통제.
- **모델 RBAC (2026-02 BCR 번들):** 더 많은 AI 함수가 모델 단위 접근 제어 대상이 됨 → 역할별로 허용 모델을 분리 가능.
- **보안 관점:** "모든 사용자가 아무 모델이나 호출"하는 기본 상태를 막고 최소 권한으로 시작하는 용도.

참고: https://docs.snowflake.com/en/release-notes/2026/other/2026-02-20-use-ai-functions-privilege
참고: https://docs.snowflake.com/release-notes/bcr-bundles/2026_02/bcr-2220

---

## Part II. 일반 데이터 보안·거버넌스

AI 이전부터 쓰이는 기본기입니다. AI 에이전트가 데이터를 읽는 경로도 결국 이 정책들을 거치므로, 여기가 탄탄해야 Part I의 기능도 의미가 있습니다.

### 7. 태그 기반 정책 (ABAC) — 마스킹 & 행 접근

![태그 기반 정책 개념도](images/03-tag-based-policy.svg)

- **핵심 아이디어:** 정책을 컬럼마다 따로 걸지 않고 **태그에 정책을 붙이고, 태그를 컬럼에 붙입니다.** 같은 태그를 가진 컬럼은 전부 자동 보호되므로 새 컬럼을 추가할 때 누락이 줄어듭니다.
- **마스킹 정책:** 역할에 따라 원문 또는 마스킹 값을 돌려줌.
- **행 접근 정책:** 역할·속성에 따라 보이는 행을 제한 (예: 리전별 분리).
- **제약 (문서 기준):**
  - 같은 컬럼이 마스킹 정책 시그니처와 행 접근 정책 시그니처에 동시에 들어갈 수 없음
  - 시스템 태그에는 마스킹 정책을 붙일 수 없음
  - 태그 하나가 데이터 타입별로 마스킹 정책을 하나만 가질 수 있음

```sql
-- 예시 (문법·권한은 공식 문서로 확인)
CREATE MASKING POLICY mask_email AS (val STRING) RETURNS STRING ->
  CASE WHEN IS_ROLE_IN_SESSION('PII_READER') THEN val ELSE '***MASKED***' END;

CREATE TAG pii_level;
ALTER TAG pii_level SET MASKING POLICY mask_email;          -- 태그에 정책 연결
ALTER TABLE customers MODIFY COLUMN email SET TAG pii_level = 'email';  -- 컬럼에 태그 부착
```

참고: https://docs.snowflake.com/en/user-guide/tag-based-masking-policies
참고: https://docs.snowflake.com/en/user-guide/tag-based-row-access-policies
참고: https://docs.snowflake.com/en/user-guide/tag-based-policies

### 8. 데이터 분류 (Sensitive Data Classification)

- **무엇을 하나:** 테이블을 스캔해 이메일, 전화번호, 주민번호 같은 **PII 컬럼을 찾아 태그를 자동 부착**합니다.
- **추천 순서:**
  1. 분류 프로필을 먼저 테스트 (결과가 맞는지 샘플 확인)
  2. 자동 분류 활성화
  3. 태그가 붙으면 7번의 마스킹 정책이 자동 적용
- **예시 호출 (쿡북 기준, 문법 재확인 필요):**

```sql
CALL SYSTEM$CLASSIFY('mydb.myschema.customers', {'auto_tag': true});
```

- **주의:** 분류 결과도 사람이 검토해야 함 (오탐·누락 모두 가능).

참고: https://docs.snowflake.com/en/user-guide/security-column-intro.md
쿡북: https://docs.snowflake.com/developer-guide/cortex-ai-cookbook/pii-redaction

### 9. Access History & 컬럼 리니지 — "누가 무엇을 봤나"

![Access History 개념도](images/04-access-history.svg)

- **무엇을 하나:** 쿼리 한 건마다 접근한 객체, 사용자, 적용된 정책을 한 행으로 기록합니다.
- **보관:** 약 1년 (ACCOUNT_USAGE / ORGANIZATION_USAGE 스키마)
- **중요한 필드:** `user_name`, `direct_objects_accessed`, `policies_referenced` (마스킹·행 접근 정책이 걸린 쿼리인지 확인)
- **리니지:** 쓰기 작업에서 소스 컬럼 → 대상 컬럼 흐름을 보여줌 → 침해 범위 산정에 유용
- **주의:** 구문 구조에 따라 QUERY_HISTORY의 모든 항목이 ACCESS_HISTORY에 기록되지는 않음.

```sql
-- 예시: 최근 7일간 customers 테이블을 읽은 사용자와 적용된 정책
SELECT query_id, user_name, direct_objects_accessed, policies_referenced, query_start_time
FROM SNOWFLAKE.ACCOUNT_USAGE.ACCESS_HISTORY
WHERE query_start_time > DATEADD(day, -7, CURRENT_TIMESTAMP())
  AND direct_objects_accessed::STRING ILIKE '%customers%'
ORDER BY query_start_time DESC;
```

참고: https://docs.snowflake.com/en/user-guide/access-history
참고: https://docs.snowflake.com/en/sql-reference/account-usage/access_history

### 10. 네트워크 정책 & Private Link — "어디서 접속할 수 있나"

- **네트워크 정책:** IP 허용 목록(allowlist)과 차단 목록(blocklist)을 계정/사용자 단위로 적용. 에이전트 서비스 계정은 사내 IP 대역으로 제한하는 식으로 활용.
- **Private Link:** AWS PrivateLink, Azure Private Link, GCP Private Service Connect로 공용 인터넷을 거치지 않고 접속.
- **AI 관점:** 에이전트 또는 외부 MCP 서버가 Snowflake에 붙는 경로를 네트워크 단에서 먼저 좁히면, 탈취된 토큰만으로는 접속이 어렵습니다.
- **미검증:** 네트워크 정책이 ACCESS_HISTORY에 어떻게 남는지는 이번 조사에서 확인 못함.

참고: Snowflake 공식 문서의 "Network policies" 항목 (이번 검색에서 URL은 확인하지 못함)

### 11. Tri-Secret Secure (BYOK) — "키는 누가 쥐고 있나"

- **무엇을 하나:** 고객 관리 키(customer-managed key)를 Snowflake 키와 조합해 데이터를 암호화. 고객 키가 없으면 Snowflake도 복호화할 수 없음.
- **효과:** 고객이 키 접근을 철회하면 Snowflake 측에서도 데이터를 읽을 수 없음 → 규제 대응, 최종 통제권 확보에 사용.
- **주의:** 구성 복잡도와 운영 부담이 큼. 도입 전 아키텍처 검토 필요.

참고: Snowflake 공식 문서의 "Tri-Secret Secure" 항목 (이번 검색에서 URL은 확인하지 못함)

### 12. Data Exfiltration Policy (미검증)

- 에이전트가 데이터를 외부로 내보내는 것을 정책으로 막는 기능으로 제3자 요약에서 Preview로 언급됨.
- 공식 출처를 찾지 못했으므로 **도입 판단 전 공식 문서로 확인** 필요.

---

## Part III. SQL 쿼리 & 데이터 적재 예시

실행 가능한 전체 스크립트는 `sql/` 폴더에 있습니다. 여기서는 흐름과 핵심 문장만 보여 줍니다.

| 파일 | 내용 |
|---|---|
| [`sql/01_load.sql`](sql/01_load.sql) | 웨어하우스·스테이지·파일 포맷, COPY INTO, Snowpipe, 적재 감사, Stream + Task |
| [`sql/02_query_basics.sql`](sql/02_query_basics.sql) | 필터·집계·윈도우 함수, VARIANT/FLATTEN, Time Travel, 클론, MERGE |
| [`sql/03_security_queries.sql`](sql/03_security_queries.sql) | 로그인 실패, 고위험 역할, 대량 스캔, PII 접근 이력 (ACCOUNT_USAGE) |
| [`sql/04_cortex_ai.sql`](sql/04_cortex_ai.sql) | SQL 안에서 `AI_COMPLETE`, `AI_REDACT` 호출 |

### 1. 적재 흐름

![데이터 적재 흐름](images/05-loading-flow.svg)

```mermaid
flowchart LR
    A[원본 파일<br/>CSV / JSON] --> B[스테이지<br/>@raw_stage]
    B -->|COPY INTO 배치| C[(테이블)]
    B -->|Snowpipe 자동| C
    C -->|STREAM 변경 감지| D[TASK 5분 주기]
    D --> E[(정제 테이블)]
    C -.-> F[COPY_HISTORY 감사]
```

### 2. 적재 핵심 문장

```sql
-- 스테이지 만들기 + 파일 확인
CREATE OR REPLACE STAGE raw_stage FILE_FORMAT = (TYPE = CSV SKIP_HEADER = 1);
LIST @raw_stage/auth/;

-- 드라이런: 실제 적재 없이 오류만 확인
COPY INTO auth_events FROM @raw_stage/auth/ VALIDATION_MODE = RETURN_ERRORS;

-- 적재: 오류 파일만 건너뛰기
COPY INTO auth_events FROM @raw_stage/auth/
  PATTERN = '.*auth.*[.]csv[.]gz' ON_ERROR = 'SKIP_FILE';

-- 자동 적재 (Snowpipe)
CREATE PIPE auth_pipe AUTO_INGEST = TRUE AS
  COPY INTO auth_events FROM @raw_stage/auth/;
```

> 자주 하는 실수: `PUT`은 SnowSQL/CLI에서만 동작하고 웹 UI에서는 안 됩니다. 로컬 파일은 CLI로 올리거나, 클라우드 스토리지에 먼저 두고 외부 스테이지를 쓰세요.

### 3. 조회 핵심 문장

```sql
-- 기본 + 윈도우 함수: 사용자별 2초 미만 연속 시도
SELECT user_name, event_time,
       DATEDIFF('second', LAG(event_time) OVER (PARTITION BY user_name ORDER BY event_time), event_time) AS gap_sec
FROM auth_events
QUALIFY gap_sec < 2;

-- VARIANT 필드 꺼내고 배열 펼치기
SELECT src:user::STRING AS user_name, f.value::STRING AS ip
FROM raw_json, LATERAL FLATTEN(input => src:ips) f;

-- 1시간 전 시점과 비교 (Time Travel)
SELECT COUNT(*) FROM auth_events AT (OFFSET => -3600);
```

### 4. 보안 쿼리 (ACCOUNT_USAGE)

```sql
-- 최근 24시간 로그인 실패가 10회 이상인 IP/사용자
SELECT client_ip, user_name, COUNT(*) AS fail_cnt
FROM SNOWFLAKE.ACCOUNT_USAGE.LOGIN_HISTORY
WHERE is_success = 'NO' AND event_timestamp >= DATEADD(hour, -24, CURRENT_TIMESTAMP())
GROUP BY client_ip, user_name
HAVING fail_cnt >= 10;
```

> ACCOUNT_USAGE 뷰는 지연(수십 분~수 시간)이 있습니다. 실시간 대응이 필요하면 조회 함수나 알림 기능을 따로 검토하세요.

### 5. Cortex AI 호출 (SQL 안에서)

```sql
SELECT AI_COMPLETE('<model>',
  '다음 인증 이벤트가 의심스러운지 benign/suspicious로만 답해: ' || user_name || ' ' || result) AS verdict
FROM auth_events
WHERE result = 'FAILURE'
LIMIT 20;
```

> 모델 이름은 계정에서 지원하는 모델로 바꾸세요. AI 함수는 토큰 단위로 과금되므로 `LIMIT`으로 먼저 비용을 확인하세요.

참고: https://docs.snowflake.com/en/sql-reference/sql/copy-into-table
참고: https://docs.snowflake.com/en/user-guide/data-load-snowpipe-intro
참고: https://docs.snowflake.com/en/sql-reference/account-usage

## 미검증 / 추가 조사 필요

| 항목 | 내용 | 상태 |
|---|---|---|
| Data Exfiltration Policy | 에이전트 데이터 유출 방지 정책 | 제3자 요약에서만 Preview로 언급, 공식 출처 확인 못함 |
| Cortex Guard | prompt injection ML 탐지 (Guardrails 이전 명칭으로 보임) | 명칭·상태 불일치, 확인 필요 |
| Multi-Party Authorization | 민감 작업 다자 승인 | 제3자 요약에서만 언급 |
| Connected Audit Access / External Engine Access Management | 외부 감사·엔진 접근 관리 | Private Preview로 언급, 미검증 |
| `SYSTEM$CLASSIFY` 정확한 시그니처 | 옵션·반환값 | 쿡북 예시 기준, 레퍼런스 확인 필요 |
| 네트워크 정책 ↔ Access History | 정책 접속 차단이 기록되는지 | 미확인 |
| 스크린샷 관련 보안 기능 | 요청 내용 중 "screenshot" 항목 | 어떤 기능을 뜻하는지 특정 못함 |

## 다음 단계 제안

1. 계정에서 `AI_SETTINGS` 현재 값과 Guardrails 모드 확인 → `LOG`로 시작
2. Trust Center에서 AI Security 스캐너 패키지 활성 여부 확인 (자동 활성화 비용 점검)
3. 민감 테이블에 `SYSTEM$CLASSIFY` 프로필 테스트 → 태그 기반 마스킹 연결
4. `ACCESS_HISTORY`와 `CORTEX_AI_GUARDRAILS_USAGE_HISTORY`를 SIEM에 연동
5. 에이전트 역할의 권한을 `USE AI FUNCTIONS`·모델 RBAC·네트워크 정책으로 최소화
6. 미검증 항목은 공식 문서·릴리스 노트에서 상태 확인 후 이 README 갱신

---

## 부록: 실제 스크린샷 넣는 방법

이 노트의 그림은 **개념도(SVG)** 입니다. 실제 Snowsight 화면이 필요하면 다음 순서로 추가하세요.

1. 본인 계정의 Snowsight(Trust Center, Governance 메뉴 등)에서 화면 캡처
2. 개인정보·계정명·IP가 보이면 가린 뒤 저장 (예: `images/screens/trust-center.png`)
3. README에 한 줄 추가:

```markdown
![Trust Center AI Security 탭](images/screens/trust-center.png)
```

캡처 대상 추천: Trust Center AI Security 탭, 태그 기반 정책이 붙은 테이블 상세 화면, Access History 조회 결과 화면.

> 참고: 저는 본인 Snowflake 계정에 접속할 수 없어서 실제 화면 캡처는 포함하지 않았습니다.
