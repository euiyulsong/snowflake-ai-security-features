-- ============================================================
-- 03. 보안 관점 쿼리 (ACCOUNT_USAGE 기반)
-- ACCOUNT_USAGE 뷰는 지연(보통 수십 분~수 시간)이 있고, ACCOUNTADMIN 또는 권한 있는 역할이 필요합니다.
-- 뷰 이름·컬럼은 버전에 따라 다를 수 있으니 공식 문서로 확인하세요.
-- ============================================================

USE ROLE ACCOUNTADMIN;

-- 1) 최근 24시간 로그인 실패 (IP별로 묶어 브루트포스 의심 찾기)
SELECT client_ip,
       user_name,
       COUNT(*) AS fail_cnt,
       MIN(event_timestamp) AS first_fail,
       MAX(event_timestamp) AS last_fail
FROM SNOWFLAKE.ACCOUNT_USAGE.LOGIN_HISTORY
WHERE is_success = 'NO'
  AND event_timestamp >= DATEADD(hour, -24, CURRENT_TIMESTAMP())
GROUP BY client_ip, user_name
HAVING fail_cnt >= 10
ORDER BY fail_cnt DESC;

-- 2) 고위험 역할 부여 현황 (ACCOUNTADMIN, SECURITYADMIN 등 활성 부여만)
SELECT grantee_name,
       role,
       granted_by,
       created_on
FROM SNOWFLAKE.ACCOUNT_USAGE.GRANTS_TO_USERS
WHERE role IN ('ACCOUNTADMIN', 'SECURITYADMIN', 'SYSADMIN')
  AND deleted_on IS NULL
ORDER BY created_on DESC;

-- 3) 대량 데이터 스캔 쿼리 (데이터 유출·비정상 대량 조회 탐지)
SELECT user_name,
       query_id,
       start_time,
       bytes_scanned / POWER(1024, 3) AS gb_scanned,
       LEFT(query_text, 200)          AS query_head
FROM SNOWFLAKE.ACCOUNT_USAGE.QUERY_HISTORY
WHERE start_time >= DATEADD(day, -1, CURRENT_TIMESTAMP())
  AND bytes_scanned > 10 * POWER(1024, 3)   -- 10GB 초과
ORDER BY gb_scanned DESC
LIMIT 50;

-- 4) PII 테이블 접근 이력 + 적용된 정책 (ACCESS_HISTORY의 배열을 펼쳐서 확인)
SELECT ah.query_id,
       ah.user_name,
       ah.query_start_time,
       f.value:objectName::STRING AS accessed_object,
       ah.policies_referenced
FROM SNOWFLAKE.ACCOUNT_USAGE.ACCESS_HISTORY ah,
     LATERAL FLATTEN(input => ah.direct_objects_accessed) f
WHERE ah.query_start_time >= DATEADD(day, -7, CURRENT_TIMESTAMP())
  AND f.value:objectName::STRING ILIKE '%CUSTOMERS%'
ORDER BY ah.query_start_time DESC;

-- 5) 사용자별 일일 쿼리 수 추이 (평소와 다른 급증 찾기)
SELECT user_name,
       DATE_TRUNC('day', start_time) AS day,
       COUNT(*)                      AS query_cnt
FROM SNOWFLAKE.ACCOUNT_USAGE.QUERY_HISTORY
WHERE start_time >= DATEADD(day, -14, CURRENT_TIMESTAMP())
GROUP BY user_name, day
ORDER BY day, query_cnt DESC;

-- 6) 가드레일 탐지 내역 (Cortex AI Guardrails 사용 시)
SELECT *
FROM SNOWFLAKE.ACCOUNT_USAGE.CORTEX_AI_GUARDRAILS_USAGE_HISTORY
ORDER BY 1 DESC
LIMIT 100;
