-- ============================================================
-- 02. 기본 쿼리 패턴
-- 대상 테이블은 01_load.sql에서 만든 auth_events를 사용합니다.
-- ============================================================

USE WAREHOUSE LOAD_WH;
USE SCHEMA SEC_LAB.RAW;

-- 1) 기본 조회 + 필터 + 정렬
SELECT event_time, user_name, src_ip, action, result
FROM auth_events
WHERE event_time >= DATEADD(day, -7, CURRENT_TIMESTAMP())
ORDER BY event_time DESC
LIMIT 100;

-- 2) 집계: 사용자별 실패 횟수
SELECT user_name,
       COUNT_IF(result = 'FAILURE') AS fail_cnt,
       COUNT(*)                      AS total_cnt,
       ROUND(fail_cnt / total_cnt, 3) AS fail_ratio   -- 같은 SELECT 안에서 alias 재사용 가능
FROM auth_events
GROUP BY user_name
HAVING fail_cnt >= 5
ORDER BY fail_cnt DESC;

-- 3) 윈도우 함수: 사용자별 직전 이벤트와의 시간 차이
SELECT user_name,
       event_time,
       LAG(event_time) OVER (PARTITION BY user_name ORDER BY event_time) AS prev_time,
       DATEDIFF('second',
                LAG(event_time) OVER (PARTITION BY user_name ORDER BY event_time),
                event_time) AS gap_sec
FROM auth_events
QUALIFY gap_sec < 2                -- QUALIFY: 윈도우 결과를 바로 필터링
ORDER BY gap_sec;                  -- 2초 미만 연속 시도 (자동화 의심 패턴)

-- 4) VARIANT + FLATTEN: JSON 배열 펼치기
--    raw_json.src 에 {"user": "...", "ips": ["1.2.3.4", "5.6.7.8"]} 형태가 있다고 가정
SELECT src:user::STRING AS user_name,
       f.value::STRING  AS ip
FROM raw_json,
     LATERAL FLATTEN(input => src:ips) f;

-- 5) 타임 트래블: 1시간 전 데이터와 비교 (보관 기간 내)
SELECT COUNT(*) AS rows_1h_ago
FROM auth_events AT (OFFSET => -3600);

-- 6) 샘플링: 큰 테이블을 빠르게 훑어보기 (1% 행 샘플)
SELECT * FROM auth_events SAMPLE (1) LIMIT 50;

-- 7) 제로 카피 클론: 데이터를 복사하지 않고 실험용 사본 만들기
CREATE OR REPLACE TABLE auth_events_test CLONE auth_events;

-- 8) 직전 쿼리 결과 재사용 (다시 실행하지 않고 결과만 조회)
SELECT * FROM TABLE(RESULT_SCAN(LAST_QUERY_ID())) LIMIT 10;

-- 9) MERGE: 새 데이터를 기존 테이블에 중복 없이 반영 (upsert)
MERGE INTO auth_clean t
USING (SELECT * FROM auth_events WHERE event_time >= DATEADD(day, -1, CURRENT_TIMESTAMP())) s
  ON t.event_time = s.event_time AND t.user_name = s.user_name AND t.src_ip = s.src_ip
WHEN NOT MATCHED THEN
  INSERT (event_time, user_name, src_ip, action, result)
  VALUES (s.event_time, s.user_name, s.src_ip, s.action, s.result);
