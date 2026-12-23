-- ============================================================
-- 04. SQL 안에서 Cortex AI 호출 예시
-- 모델 이름은 계정에서 지원하는 모델로 바꾸세요. (<model> 자리에 입력)
-- 권한: SNOWFLAKE.CORTEX_USER 데이터베이스 롤 필요, 사용 시 크레딧/토큰 과금
-- ============================================================

USE WAREHOUSE LOAD_WH;
USE SCHEMA SEC_LAB.RAW;

-- 1) 단일 프롬프트 호출
SELECT AI_COMPLETE('<model>', '다음 로그를 한 문장으로 요약해줘: ' || 'user=admin, 5 failed logins from 10.0.0.5');

-- 2) 로그 행마다 위험도 판단 (대량 적용 전에는 LIMIT으로 비용 먼저 확인)
SELECT event_time,
       user_name,
       action,
       AI_COMPLETE('<model>',
         '다음 인증 이벤트가 의심스러운지 "benign" 또는 "suspicious" 중 하나로만 답해: '
         || user_name || ' ' || action || ' ' || result) AS verdict
FROM auth_events
WHERE result = 'FAILURE'
LIMIT 20;

-- 3) 텍스트의 PII 마스킹 (AI_REDACT)
SELECT AI_REDACT('고객 홍길동, 전화 010-1234-5678, 이메일 test@example.com') AS redacted;

-- 4) 마스킹한 결과만 다른 팀에 공유하는 뷰
CREATE OR REPLACE VIEW ticket_redacted_v AS
SELECT ticket_id,
       AI_REDACT(ticket_text) AS ticket_text_redacted
FROM support_tickets;
