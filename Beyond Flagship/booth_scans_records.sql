WITH RECURSIVE
df AS (
  SELECT
    id,
    cventregistrationtype,
    sfdcaccountid,
    mktoname,
    email,
    company,
    'Beyond Exhibitor Name All' AS followup_type,
    REPLACE(
        CASE 
            WHEN beyondexhibitornameall IS NULL THEN ''
            WHEN LEFT(beyondexhibitornameall, 1) = ';' 
                AND LEN(beyondexhibitornameall) > 1
                THEN SUBSTRING(beyondexhibitornameall, 2, LEN(beyondexhibitornameall) - 1)
            ELSE beyondexhibitornameall
        END, 'N-able', 'Nable'
    ) as field_value
  FROM marketo.leads
  WHERE beyondexhibitornameall IS NOT NULL
  UNION ALL
    SELECT
    id,
    cventregistrationtype,
    sfdcaccountid,
    mktoname,
    email,
    company,
    'Beyond Pax8 Deal Hub All' AS followup_type,
    REPLACE(
        CASE 
            WHEN beyondpax8dealhuball IS NULL THEN ''
            WHEN LEFT(beyondpax8dealhuball, 1) = ';' 
                AND LEN(beyondpax8dealhuball) > 1
                THEN SUBSTRING(beyondpax8dealhuball, 2, LEN(beyondpax8dealhuball) - 1)
            ELSE beyondpax8dealhuball
        END, 'N-able', 'Nable'
    ) as field_value
  FROM marketo.leads
  WHERE beyondpax8dealhuball IS NOT NULL
  UNION ALL
  SELECT
    id,
    cventregistrationtype,
    sfdcaccountid,
    mktoname,
    email,
    company,
    'Beyond Marketplace Exhibitor Follow Up All' AS followup_type,
    REPLACE(
        CASE 
            WHEN beyondmktplcexhibitorfollowupall IS NULL THEN ''
            WHEN LEFT(beyondmktplcexhibitorfollowupall, 1) = ';' 
                AND LEN(beyondmktplcexhibitorfollowupall) > 1
                THEN SUBSTRING(beyondmktplcexhibitorfollowupall, 2, LEN(beyondmktplcexhibitorfollowupall) - 1)
            ELSE beyondmktplcexhibitorfollowupall
        END, 'N-able', 'Nable'
    ) as field_value
  FROM marketo.leads
  WHERE beyondmktplcexhibitorfollowupall IS NOT NULL
  UNION ALL
  SELECT
    id,
    cventregistrationtype,
    sfdcaccountid,
    mktoname,
    email,
    company,
    'Beyond Pax8 Follow Up All',
    REPLACE(
        CASE 
            WHEN beyondpax8followupall IS NULL THEN ''
            WHEN LEFT(beyondpax8followupall, 1) = ';' 
                AND LEN(beyondpax8followupall) > 1
                THEN SUBSTRING(beyondpax8followupall, 2, LEN(beyondpax8followupall) - 1)
            ELSE beyondpax8followupall
        END, 'N-able', 'Nable'
    ) as field_value
  FROM marketo.leads
  WHERE beyondpax8followupall IS NOT NULL
  UNION ALL
  SELECT
    id,
    cventregistrationtype,
    sfdcaccountid,
    mktoname,
    email,
    company,
    'Beyond Coming Soon Exhibitor Follow Up All',
    REPLACE(
        CASE 
            WHEN beyondcomingsoonexhibitorfollowupall IS NULL THEN ''
            WHEN LEFT(beyondcomingsoonexhibitorfollowupall, 1) = ';' 
                AND LEN(beyondcomingsoonexhibitorfollowupall) > 1
                THEN SUBSTRING(beyondcomingsoonexhibitorfollowupall, 2, LEN(beyondcomingsoonexhibitorfollowupall) - 1)
            ELSE beyondcomingsoonexhibitorfollowupall
        END, 'N-able', 'Nable'
    ) as field_value
  FROM marketo.leads
  WHERE beyondcomingsoonexhibitorfollowupall IS NOT NULL
),
split_values (
  id,
  cventregistrationtype,
  sfdcaccountid,
  mktoname,
  email,
  company,
  followup_type,
  field_value,
  part,
  split_value
) AS (
  SELECT
    id,
    cventregistrationtype,
    sfdcaccountid,
    mktoname,
    email,
    company,
    followup_type,
    field_value,
    1,
    TRIM(SPLIT_PART(field_value, ';', 1))
  FROM df
  UNION ALL
  SELECT
    sv.id,
    sv.cventregistrationtype,
    sv.sfdcaccountid,
    sv.mktoname,
    sv.email,
    sv.company,
    sv.followup_type,
    sv.field_value,
    sv.part + 1,
    TRIM(SPLIT_PART(sv.field_value, ';', sv.part + 1))
  FROM split_values sv
  WHERE TRIM(SPLIT_PART(sv.field_value, ';', sv.part + 1)) <> ''
),
base_questions AS (
  SELECT
    id,
    mktoname,
    email,
    company,
    followup_type,
    split_value AS field_value,
    CASE
      WHEN POSITION('-' IN split_value) > 0 THEN TRIM(SPLIT_PART(split_value, '-', 1))
      ELSE split_value
    END AS vendor,
    CASE
      WHEN POSITION('-' IN split_value) > 0 THEN TRIM(SPLIT_PART(split_value, '-', 2))
      ELSE NULL
    END AS question
  FROM split_values
  --WHERE split_value IS NOT NULL AND split_value <> ''
),
split_questions (
  id,
  mktoname,
  email,
  company,
  followup_type,
  field_value,
  vendor,
  question,
  question_part,
  question_split
) AS (
  -- Anchor: rows with :: in question
  SELECT
    id,
    mktoname,
    email,
    company,
    followup_type,
    field_value,
    vendor,
    question,
    1,
    SPLIT_PART(question, '::', 1)
  FROM base_questions
  WHERE question IS NOT NULL AND POSITION('::' IN question) > 0

  UNION ALL

  -- Recursive: split remaining parts
  SELECT
    sq.id,
    sq.mktoname,
    sq.email,
    sq.company,
    sq.followup_type,
    sq.field_value,
    sq.vendor,
    sq.question,
    sq.question_part + 1,
    SPLIT_PART(sq.question, '::', sq.question_part + 1)
  FROM split_questions sq
  WHERE SPLIT_PART(sq.question, '::', sq.question_part + 1) <> ''
),
final_output AS (
  -- Include all recursive splits
  SELECT
    id as leadid,
    mktoname,
    email,
    company,
    followup_type,
    field_value,
    vendor,
    question,
    question_part,
    TRIM(REGEXP_REPLACE(question_split, '^;\\s*', '')) AS split_question,
    CASE
        WHEN question in ('NFR/Trial', 'Schedule a Demo', 'Schedule Demo Post', 'Scheduled a Demo', 'SCHEDULED DEMO AT BOOTH', 'Interested/Needs more info', 'Interested / needs more info', 'Change of Channel', 'Purchase') THEN 'Hot Lead'
        ELSE 'Warm Lead'
    END as lead_type
  FROM split_questions

  UNION ALL
  -- Include base rows without :: in question
  SELECT
    id as leadid,
    mktoname,
    email,
    company,
    followup_type,
    field_value,
    vendor,
    COALESCE(question, 'none') AS question,
    1 AS question_part,
    COALESCE(TRIM(REGEXP_REPLACE(question, '^;\\s*', '')), 'none') AS split_question,
    CASE
        WHEN question in ('NFR/Trial', 'Schedule a Demo', 'Schedule Demo Post', 'Scheduled a Demo', 'SCHEDULED DEMO AT BOOTH', 'Interested/Needs more info', 'Interested / needs more info', 'Change of Channel', 'Purchase') THEN 'Hot Lead'
        ELSE 'Warm Lead'
    END as lead_type
  FROM base_questions
  WHERE question IS NULL OR POSITION('::' IN question) = 0
)
SELECT *
FROM final_output
where split_question notnull and split_question != ' '
ORDER BY leadid DESC, question, question_part