-- ============================================================
-- 01. 데이터 적재 (Loading) 예시
-- 흐름: 파일 → 스테이지 → COPY INTO → 테이블 → (선택) Snowpipe 자동화
-- 주의: 예시 스크립트입니다. 개발 계정에서 먼저 실행하고, 권한·경로는 환경에 맞게 수정하세요.
-- ============================================================

-- 0) 준비: 웨어하우스, 데이터베이스, 스키마
USE ROLE SYSADMIN;
CREATE WAREHOUSE IF NOT EXISTS LOAD_WH
  WAREHOUSE_SIZE = 'XSMALL'
  AUTO_SUSPEND   = 60          -- 60초 유휴 시 자동 중지 (비용 절감)
  AUTO_RESUME    = TRUE;
CREATE DATABASE IF NOT EXISTS SEC_LAB;
CREATE SCHEMA   IF NOT EXISTS SEC_LAB.RAW;
USE WAREHOUSE LOAD_WH;
USE SCHEMA SEC_LAB.RAW;

-- 1) 파일 포맷: 파일을 어떻게 읽을지 정의
CREATE OR REPLACE FILE FORMAT csv_fmt
  TYPE = CSV
  SKIP_HEADER = 1
  FIELD_OPTIONALLY_ENCLOSED_BY = '"'
  NULL_IF = ('', 'NULL');

CREATE OR REPLACE FILE FORMAT json_fmt
  TYPE = JSON
  STRIP_OUTER_ARRAY = TRUE;

-- 2) 스테이지: 파일이 놓이는 위치
--    내부 스테이지 (Snowflake 관리 저장소)
CREATE OR REPLACE STAGE raw_stage
  FILE_FORMAT = csv_fmt;

--    외부 스테이지 예시 (S3). 스토리지 통합(STORAGE INTEGRATION) 설정이 먼저 필요
-- CREATE OR REPLACE STAGE s3_stage
--   URL = 's3://my-bucket/security-logs/'
--   STORAGE_INTEGRATION = my_s3_int
--   FILE_FORMAT = csv_fmt;

--    로컬 파일 업로드 (SnowSQL / Snowflake CLI에서만 동작, 웹 UI 불가)
-- PUT file:///data/auth_2026_12_23.csv @raw_stage/auth/ AUTO_COMPRESS = TRUE;

-- 스테이지 안의 파일 확인
LIST @raw_stage/auth/;

-- 3) 대상 테이블
CREATE OR REPLACE TABLE auth_events (
  event_time  TIMESTAMP_NTZ,
  user_name   STRING,
  src_ip      STRING,
  action      STRING,
  result      STRING
);

-- 4) 드라이런: 실제 적재 없이 오류만 미리 확인
COPY INTO auth_events
  FROM @raw_stage/auth/
  FILE_FORMAT = (FORMAT_NAME = csv_fmt)
  VALIDATION_MODE = RETURN_ERRORS;

-- 5) 적재 (COPY INTO)
COPY INTO auth_events
  FROM @raw_stage/auth/
  FILE_FORMAT = (FORMAT_NAME = csv_fmt)
  PATTERN     = '.*auth.*[.]csv[.]gz'   -- 파일 이름 패턴으로 필터
  ON_ERROR    = 'SKIP_FILE';            -- 오류 파일만 건너뛰고 계속 (기본값은 ABORT_STATEMENT)

-- 6) 반정형 JSON 로그 → VARIANT 컬럼에 원본 그대로 적재
CREATE OR REPLACE TABLE raw_json (
  src        VARIANT,
  loaded_at  TIMESTAMP_LTZ DEFAULT CURRENT_TIMESTAMP()
);

COPY INTO raw_json (src)
  FROM (SELECT $1 FROM @raw_stage/json/)
  FILE_FORMAT = (FORMAT_NAME = json_fmt)
  ON_ERROR = 'CONTINUE';

-- VARIANT 필드 꺼내기 (콜론 표기법 + 캐스팅)
SELECT src:user::STRING     AS user_name,
       src:src_ip::STRING   AS src_ip,
       src:event_time::TIMESTAMP_NTZ AS event_time
FROM raw_json;

-- 7) Snowpipe: 새 파일이 스테이지에 도착하면 자동 적재 (클라우드 이벤트 연동 필요)
CREATE OR REPLACE PIPE auth_pipe
  AUTO_INGEST = TRUE
  AS
  COPY INTO auth_events
  FROM @raw_stage/auth/
  FILE_FORMAT = (FORMAT_NAME = csv_fmt);

SELECT SYSTEM$PIPE_STATUS('auth_pipe');   -- 파이프 상태 확인

-- 8) 적재 감사: 최근 24시간 어떤 파일이 얼마나 들어왔는지
SELECT file_name, status, row_count, error_count, last_load_time
FROM TABLE(INFORMATION_SCHEMA.COPY_HISTORY(
  TABLE_NAME => 'AUTH_EVENTS',
  START_TIME => DATEADD(day, -1, CURRENT_TIMESTAMP())
))
ORDER BY last_load_time DESC;

-- 9) 증분 처리: 스트림(변경 추적) + 태스크(주기 실행)
CREATE OR REPLACE TABLE auth_clean LIKE auth_events;

CREATE OR REPLACE STREAM auth_stream ON TABLE auth_events;

CREATE OR REPLACE TASK merge_auth
  WAREHOUSE = LOAD_WH
  SCHEDULE  = '5 MINUTE'
  WHEN SYSTEM$STREAM_HAS_DATA('auth_stream')
AS
  INSERT INTO auth_clean
  SELECT event_time, user_name, src_ip, action, result
  FROM auth_stream
  WHERE METADATA$ACTION = 'INSERT';

ALTER TASK merge_auth RESUME;   -- 태스크는 생성 후 RESUME해야 동작
