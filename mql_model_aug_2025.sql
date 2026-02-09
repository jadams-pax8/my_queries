--47 seconds
-- Full optimized query example for Amazon Redshift
WITH 
  -- 1. Push filtering early:
  base_activities AS (
    SELECT 
      a.marketoguid,
      a.leadid,
      a.activitydate,
      a.reason,
      a.newvalue,
      a.oldvalue,
      TRY_CAST(a.newvalue AS INTEGER) AS new_lead_score,
      TRY_CAST(a.oldvalue AS INTEGER) AS old_lead_score,
      CASE
        WHEN a.reason LIKE '%Partner Lifecycle%' THEN SUBSTRING(a.reason FROM POSITION('Partner Lifecycle' IN a.reason))
        WHEN a.reason LIKE '%Prospect Lifecycle%' THEN SUBSTRING(a.reason FROM POSITION('Prospect Lifecycle' IN a.reason))
        WHEN a.reason LIKE '%Email%' THEN SUBSTRING(a.reason FROM POSITION('Email' IN a.reason))
        WHEN a.reason LIKE '%Event%' THEN SUBSTRING(a.reason FROM POSITION('Event' IN a.reason))
        WHEN a.reason LIKE '%Form%' THEN SUBSTRING(a.reason FROM POSITION('Form' IN a.reason))
        WHEN a.reason LIKE '%Web%' THEN SUBSTRING(a.reason FROM POSITION('Web' IN a.reason))
        WHEN LOWER(a.reason) = 'merge (leaddb)' THEN 'Merged Lead'
        WHEN a.reason LIKE 'Changed by Smart Campaign OP-Scoring%Retro Partner Sign Up action Change Score' THEN 'Retro Partner Signup'
        WHEN a.reason = 'Changed by Smart Campaign PC-2024-Prospect WarmUp Campaign Parent-NA-2124.SC-07-Manual MQL Pilot action Change Score'
             THEN 'Web - Clicks from Campaigns action Change Score-PC-2024-Prospect WarmUp Campaign Parent-NA-2124'
        WHEN a.reason = 'Changed by Smart Campaign OP-Scoring-EMEA-2094.ZZ-Firmographic-MPN action Change Score'
             THEN 'Web - Clicks from Campaigns action Change Score'
        WHEN a.reason LIKE '%Manual%' THEN SUBSTRING(a.reason FROM POSITION('Manual' IN a.reason))
        ELSE a.reason
      END AS categorized_reason
    FROM marketo.activities a
    WHERE a.primaryattributevalue = 'Behavior Score'
      AND TRY_CAST(a.newvalue AS INTEGER) >= 30
      AND (TRY_CAST(a.oldvalue AS INTEGER) < 30 OR a.oldvalue IS NULL)
      AND a.activitytypeid = '13'
      -- Exclude rows having any undesired reason values (computed via the same CASE logic)
      AND (
           CASE
             WHEN a.reason LIKE '%Partner Lifecycle%' THEN SUBSTRING(a.reason FROM POSITION('Partner Lifecycle' IN a.reason))
             WHEN a.reason LIKE '%Prospect Lifecycle%' THEN SUBSTRING(a.reason FROM POSITION('Prospect Lifecycle' IN a.reason))
             WHEN a.reason LIKE '%Email%' THEN SUBSTRING(a.reason FROM POSITION('Email' IN a.reason))
             WHEN a.reason LIKE '%Event%' THEN SUBSTRING(a.reason FROM POSITION('Event' IN a.reason))
             WHEN a.reason LIKE '%Form%' THEN SUBSTRING(a.reason FROM POSITION('Form' IN a.reason))
             WHEN a.reason LIKE '%Web%' THEN SUBSTRING(a.reason FROM POSITION('Web' IN a.reason))
             WHEN LOWER(a.reason) = 'merge (leaddb)' THEN 'Merged Lead'
             WHEN a.reason LIKE 'Changed by Smart Campaign OP-Scoring%Retro Partner Sign Up action Change Score' THEN 'Retro Partner Signup'
             WHEN a.reason = 'Changed by Smart Campaign PC-2024-Prospect WarmUp Campaign Parent-NA-2124.SC-07-Manual MQL Pilot action Change Score'
                  THEN 'Web - Clicks from Campaigns action Change Score-PC-2024-Prospect WarmUp Campaign Parent-NA-2124'
             WHEN a.reason = 'Changed by Smart Campaign OP-Scoring-EMEA-2094.ZZ-Firmographic-MPN action Change Score'
                  THEN 'Web - Clicks from Campaigns action Change Score'
             WHEN a.reason LIKE '%Manual%' THEN SUBSTRING(a.reason FROM POSITION('Manual' IN a.reason))
             ELSE a.reason
           END
      ) NOT IN (
         'Partner Lifecycle.Z07-Reset MQL action Change Score',
         'Prospect Lifecycle.07-Reset MQL action Change Score',
         'Prospect Lifecycle.Z07-Reset MQL action Change Score',
         'Manual MQL Pilot action Change Score',
         'Manual person edit',
         'Merged Lead'
      )
     order by marketoguid desc
  ),
  -- 2. Build the main MQL set (no ORDER BY needed here)
  mql_date AS (
    SELECT 
      marketoguid,
      leadid,
      activitydate AS MQL_date,
      reason,
      new_lead_score,
      old_lead_score,
      categorized_reason,
      CASE
        WHEN reason LIKE '%Partner Lifecycle%' THEN 'Partner Lifecycle'
        WHEN reason LIKE '%Prospect Lifecycle%' THEN 'Prospect Lifecycle'
        WHEN reason LIKE '%Email%' THEN 'Email'
        WHEN reason LIKE '%Event%' THEN 'Event'
        WHEN reason LIKE '%Form%' THEN 'Form'
        WHEN reason LIKE '%Web%' THEN 'Web'
        WHEN reason = 'Changed by Smart Campaign PC-2024-Prospect WarmUp Campaign Parent-NA-2124.SC-07-Manual MQL Pilot action Change Score' THEN 'Web'
        WHEN reason = 'Changed by Smart Campaign OP-Scoring-EMEA-2094.ZZ-Firmographic-MPN action Change Score' THEN 'Web'
        WHEN reason LIKE '%Manual%' THEN 'Manual Edit'
        WHEN LOWER(reason) = 'merge (leaddb)' THEN 'Merged Lead'
        WHEN categorized_reason = 'Retro Partner Signup' THEN 'Retro Partner Signup'
        ELSE 'Other'
      END AS MQL_Reason_Medium
    FROM base_activities
  ),
  -- 3. Other CTEs use mql_date and join only to already–filtered activities.
  booth_visits AS (
    SELECT
      mql.leadid,
      mql.MQL_date,
      a.primaryattributevalue AS Event_Attended,
      a.newvalue,
      a.activitydate AS booth_visit_date,
      ROW_NUMBER() OVER (
         PARTITION BY mql.leadid 
         ORDER BY ABS(EXTRACT(EPOCH FROM (mql.MQL_date - a.activitydate)))
      ) AS rn
    FROM mql_date mql
    JOIN marketo.activities a ON mql.leadid = a.leadid
    WHERE (a.newstatus IN ('Visited Booth') OR a.status IN ('Visited Booth'))
      AND a.activitydate <= mql.MQL_date
  ),
  icap_interests AS (
    SELECT
      mql.leadid,
      mql.MQL_date,
      a.newvalue AS iCap_Interest,
      a.activitydate AS icap_interest_date,
      ROW_NUMBER() OVER (
         PARTITION BY mql.leadid 
         ORDER BY ABS(EXTRACT(EPOCH FROM (mql.MQL_date - a.activitydate)))
      ) AS rn
    FROM mql_date mql
    JOIN marketo.activities a ON mql.leadid = a.leadid
    WHERE a.primaryattributevalue = 'iCap Event Interest'
      AND a.activitydate <= mql.MQL_date
  ),
  attended_events AS (
    SELECT
      mql.leadid,
      mql.MQL_date,
      mql.categorized_reason,
      CASE 
        WHEN a.activitydate BETWEEN mql.MQL_date - INTERVAL '2 day' AND mql.MQL_date 
          THEN a.primaryattributevalue 
        ELSE NULL 
      END AS Attended_Event_Name,
      CASE 
        WHEN a.activitydate BETWEEN mql.MQL_date - INTERVAL '2 day' AND mql.MQL_date 
          THEN a.activitydate 
        ELSE NULL 
      END AS attended_event_date,
      ROW_NUMBER() OVER (
         PARTITION BY mql.leadid 
         ORDER BY 
           CASE WHEN a.activitydate BETWEEN mql.MQL_date - INTERVAL '2 day' AND mql.MQL_date THEN 0 ELSE 1 END,
           ABS(EXTRACT(EPOCH FROM (mql.MQL_date - a.activitydate)))
      ) AS rn
    FROM mql_date mql
    LEFT JOIN marketo.activities a 
      ON mql.leadid = a.leadid 
         AND a.primaryattributevalue LIKE 'EV-%'
         AND a.activitydate <= mql.MQL_date
    WHERE mql.categorized_reason IN (
         'Event - Industry Event Attended action Change Score',
         'Event - Pax8 Event Attended action Change Score'
    )
  ),
  pre_mql_form_fill_activities AS (
    SELECT
      mql.leadid,
      a.activitydate AS form_fill_date,
      mql.MQL_date,
      mql.categorized_reason,
      mql.MQL_Reason_Medium,
      mql.new_lead_score,
      mql.old_lead_score,
      CASE
        WHEN LOWER(a.primaryattributevalue) LIKE '%schedule a call%' THEN 'Schedule a Call'
        WHEN LOWER(a.primaryattributevalue) LIKE '%schedule a demo%' THEN 'Schedule a Demo'
        ELSE a.primaryattributevalue
      END AS form_name,
      a.queryparameters,
      REGEXP_SUBSTR(a.queryparameters, 'utm_source=([^&]+)', 1, 1, 'e') AS raw_source,
      REGEXP_SUBSTR(a.queryparameters, 'utm_medium=([^&]+)', 1, 1, 'e') AS raw_medium,
      REGEXP_SUBSTR(a.queryparameters, 'utm_campaign=([^&]+)', 1, 1, 'e') AS raw_campaign,
      COALESCE(NULLIF(REGEXP_SUBSTR(a.queryparameters, 'utm_source=([^&]+)', 1, 1, 'e'), ''), 'organic') AS source,
      COALESCE(NULLIF(REGEXP_SUBSTR(a.queryparameters, 'utm_medium=([^&]+)', 1, 1, 'e'), ''), 'organic') AS medium,
      COALESCE(NULLIF(REGEXP_SUBSTR(a.queryparameters, 'utm_campaign=([^&]+)', 1, 1, 'e'), ''), 'organic') AS campaign,
      a.activitytypeid,
      at2.name,
      at2.description,
      ROW_NUMBER() OVER (
         PARTITION BY mql.leadid
         ORDER BY a.activitydate DESC
      ) AS row_num
    FROM marketo.activities a
    LEFT JOIN mql_date mql ON a.leadid = mql.leadid
    LEFT JOIN marketo.activity_types at2 ON at2.id = a.activitytypeid
    WHERE a.activitydate BETWEEN mql.MQL_date - INTERVAL '1 DAY' AND mql.MQL_date
      AND mql.categorized_reason IN (
           'Form - Fills Out Contact Form action Change Score',
           'Form - Person Created action Change Score', 
           'Form - New Person Created action Change Score',
           'Form - Gated Download action Change Score'
      )
      AND mql.MQL_Reason_Medium = 'Form'
      AND a.activitytypeid = '2'
  ),
  form_fill AS (
    SELECT * FROM pre_mql_form_fill_activities
    WHERE row_num = 1
  ),
  campaign_web_visits AS (
    SELECT
      mql.leadid,
      a.activitydate,
      mql.MQL_date,
      mql.categorized_reason,
      mql.MQL_Reason_Medium,
      mql.new_lead_score,
      mql.old_lead_score,
      a.queryparameters,
      REGEXP_SUBSTR(a.queryparameters, 'utm_source=([^&]+)', 1, 1, 'e') AS raw_source,
      REGEXP_SUBSTR(a.queryparameters, 'utm_medium=([^&]+)', 1, 1, 'e') AS raw_medium,
      REGEXP_SUBSTR(a.queryparameters, 'utm_campaign=([^&]+)', 1, 1, 'e') AS raw_campaign,
      COALESCE(NULLIF(REGEXP_SUBSTR(a.queryparameters, 'utm_source=([^&]+)', 1, 1, 'e'), ''), 'organic') AS source,
      COALESCE(NULLIF(REGEXP_SUBSTR(a.queryparameters, 'utm_medium=([^&]+)', 1, 1, 'e'), ''), 'organic') AS medium,
      COALESCE(NULLIF(REGEXP_SUBSTR(a.queryparameters, 'utm_campaign=([^&]+)', 1, 1, 'e'), ''), 'organic') AS campaign,
      a.activitytypeid,
      at2.name,
      at2.description,
      ROW_NUMBER() OVER (
         PARTITION BY mql.leadid
         ORDER BY a.activitydate DESC
      ) AS row_num
    FROM marketo.activities a
    LEFT JOIN mql_date mql ON a.leadid = mql.leadid
    LEFT JOIN marketo.activity_types at2 ON at2.id = a.activitytypeid
    WHERE a.activitydate BETWEEN mql.MQL_date - INTERVAL '1 DAY' AND mql.MQL_date
      AND mql.categorized_reason IN (
           'Web - Clicks from Campaigns action Change Score',
           'Web - Campaign Visits action Change Score'
      )
      AND a.activitytypeid = '1'
  ),
  campaign_visits AS (
    SELECT * FROM campaign_web_visits
    WHERE row_num = 1
  ),
  email_clicks AS (
    SELECT
      mql.leadid,
      a.activitydate AS form_fill_date,
      mql.MQL_date,
      mql.categorized_reason,
      mql.MQL_Reason_Medium,
      mql.new_lead_score,
      mql.old_lead_score,
      a.marketoguid,
      a.primaryattributevalue,
      a.link,
      REGEXP_SUBSTR(a.link, 'utm_source=([^&]+)', 1, 1, 'e') AS raw_source,
      REGEXP_SUBSTR(a.link, 'utm_medium=([^&]+)', 1, 1, 'e') AS raw_medium,
      REGEXP_SUBSTR(a.link, 'utm_campaign=([^&]+)', 1, 1, 'e') AS raw_campaign,
      COALESCE(NULLIF(REGEXP_SUBSTR(a.link, 'utm_source=([^&]+)', 1, 1, 'e'), ''), 'organic') AS source,
      COALESCE(NULLIF(REGEXP_SUBSTR(a.link, 'utm_medium=([^&]+)', 1, 1, 'e'), ''), 'organic') AS medium,
      COALESCE(NULLIF(REGEXP_SUBSTR(a.link, 'utm_campaign=([^&]+)', 1, 1, 'e'), ''), 'organic') AS campaign,
      a.activitytypeid,
      at2.name,
      at2.description,
      ROW_NUMBER() OVER (
         PARTITION BY mql.leadid
         ORDER BY a.activitydate DESC
      ) AS row_num
    FROM marketo.activities a
    LEFT JOIN mql_date mql ON a.leadid = mql.leadid
    LEFT JOIN marketo.activity_types at2 ON at2.id = a.activitytypeid
    WHERE a.activitydate BETWEEN mql.MQL_date - INTERVAL '1 DAY' AND mql.MQL_date
      AND mql.categorized_reason = 'Email - Clicks Link in Email action Change Score'
      AND a.activitytypeid = '11'
  ),
  email_click AS (
    SELECT * FROM email_clicks
    WHERE row_num = 1
  ),
  cumulative_score_activities AS (
    SELECT
      mql.leadid,
      mql.MQL_date,
      mql.categorized_reason,
      mql.MQL_Reason_Medium,
      mql.new_lead_score,
      mql.old_lead_score
    FROM mql_date mql
    WHERE mql.categorized_reason IN (
         'Email - Exclaimer Link action Change Score',
         'Web - Case Study action Change Score',
         'Web - Content Syndication action Change Score',
         'Web - Multiple Pages in 1 Day action Change Score',
         'Web - Resource Downloaded action Change Score',
         'Web - Searches Marketplace action Change Score',
         'Web - Searches Vendors action Change Score',
         'Web - Visits Key Webpages action Change Score'
    )
  ),
  beyond_mql AS (
    SELECT
      mql.leadid,
      mql.MQL_date,
      mql.categorized_reason,
      mql.MQL_Reason_Medium,
      mql.new_lead_score,
      mql.old_lead_score,
      CASE 
         WHEN mql.categorized_reason IN (
            'Partner Lifecycle.03.1 - Beyond MQL action Change Score',
            'Prospect Lifecycle.03.1 - Beyond MQL action Change Score'
         ) THEN 'EV-2024-06-Beyond-NA-1116'
         WHEN mql.categorized_reason IN (
            'Prospect Lifecycle.03.2 - Beyond Berlin MQL action Change Score',
            'Partner Lifecycle.03.2 - Beyond Berlin MQL action Change Score'
         ) THEN 'EV-2025-10-Beyond-EMEA-2576'
         ELSE NULL
      END AS Attended_Event_Name,
      CASE 
         WHEN mql.categorized_reason IN (
            'Partner Lifecycle.03.1 - Beyond MQL action Change Score',
            'Prospect Lifecycle.03.1 - Beyond MQL action Change Score'
         ) THEN DATE '2024-06-13'
         WHEN mql.categorized_reason IN (
            'Prospect Lifecycle.03.2 - Beyond Berlin MQL action Change Score',
            'Partner Lifecycle.03.2 - Beyond Berlin MQL action Change Score'
         ) THEN DATE '2024-10-17'
         ELSE NULL
      END AS attended_event_date,
      'Beyond' AS Interest_Category,
      NULL AS iCap_Event_Attended,
      NULL AS iCap_Interest,
      NULL AS MQL_type,
      NULL AS Interest_Category_Flag,
      NULL AS Attended_Event_Name_Existing,
      NULL AS attended_event_date_Existing,
      NULL AS form_name,
      NULL AS source,
      NULL AS medium,
      NULL AS campaign,
      NULL AS campaign_id,
      NULL AS raw_source,
      NULL AS raw_medium,
      NULL AS raw_campaign
    FROM mql_date mql
    WHERE mql.categorized_reason IN (
         'Partner Lifecycle.03.1 - Beyond MQL action Change Score',
         'Prospect Lifecycle.03.1 - Beyond MQL action Change Score',
         'Prospect Lifecycle.03.2 - Beyond Berlin MQL action Change Score',
         'Partner Lifecycle.03.2 - Beyond Berlin MQL action Change Score'
    )
  ),
  program_enrollment_mqls AS (
    SELECT
      mql.leadid,
      mql.MQL_date,
      mql.categorized_reason,
      mql.MQL_Reason_Medium,
      mql.new_lead_score,
      mql.old_lead_score,
      'Program Enrollment' AS Interest_Category,
      NULL AS MQL_type,
      NULL AS iCap_Event_Attended,
      NULL AS iCap_Interest,
      NULL AS Attended_Event_Name,
      NULL AS attended_event_date,
      NULL AS form_name,
      NULL AS source,
      NULL AS medium,
      NULL AS campaign,
      NULL AS campaign_id,
      NULL AS raw_source,
      NULL AS raw_medium,
      NULL AS raw_campaign
    FROM mql_date mql
    WHERE mql.categorized_reason = 'Form - On Copilot Reward Program List action Change Score'
  ),
 registered_events AS (
    SELECT
        mql.leadid,
        mql.MQL_date,
        CASE 
            WHEN a.activitytypeid = '46' AND a.description LIKE 'Clicked%' THEN 
                a.description
            WHEN a.activitytypeid = '46' AND a.description LIKE 'Registered%' THEN 
                TRIM(SUBSTRING(a.description FROM POSITION(':' IN a.description) + 1))
            WHEN a.activitytypeid = '44' THEN 
                a.primaryattributevalue
            WHEN a.activitytypeid = '42' THEN 
                a.primaryattributevalue
        END AS event_registered,
        a.activitydate AS event_registered_date,
        CASE 
            WHEN a.activitytypeid = '46' AND a.description LIKE 'Clicked%' THEN 
                COALESCE(NULLIF(REGEXP_SUBSTR(a.description, 'utm_source=([^&]+)', 1, 1, 'e'), ''), 'organic')
            ELSE NULL 
        END AS source,
        CASE 
            WHEN a.activitytypeid = '46' AND a.description LIKE 'Clicked%' THEN 
                COALESCE(NULLIF(REGEXP_SUBSTR(a.description, 'utm_medium=([^&]+)', 1, 1, 'e'), ''), 'organic')
            ELSE NULL 
        END AS medium,
        CASE 
            WHEN a.activitytypeid = '46' AND a.description LIKE 'Clicked%' THEN 
                COALESCE(NULLIF(REGEXP_SUBSTR(a.description, 'utm_campaign=([^&]+)', 1, 1, 'e'), ''), 'organic')
            ELSE NULL 
        END AS campaign,
        CASE
            WHEN a.activitytypeid = '46' AND a.description LIKE 'Clicked%' THEN 
                CASE
                    WHEN REGEXP_SUBSTR(a.description, 'utm_campaign=([^&]+)', 1, 1, 'e') LIKE '2022%' 
                         OR REGEXP_SUBSTR(a.description, 'utm_campaign=([^&]+)', 1, 1, 'e') LIKE '2023%' 
                         OR REGEXP_SUBSTR(a.description, 'utm_campaign=([^&]+)', 1, 1, 'e') LIKE '2024%' 
                    THEN REGEXP_SUBSTR(a.description, 'utm_campaign=([^&]+)', 1, 1, 'e')
                    WHEN REGEXP_SUBSTR(a.description, 'utm_campaign=([^&]+)', 1, 1, 'e') ~ '^[0-9]' 
                    THEN SUBSTRING(REGEXP_SUBSTR(a.description, 'utm_campaign=([^&]+)', 1, 1, 'e'), 1, 4)
                    ELSE REGEXP_SUBSTR(a.description, 'utm_campaign=([^&]+)', 1, 1, 'e')
                END
            ELSE NULL
        END AS campaign_id,
        ROW_NUMBER() OVER (
            PARTITION BY mql.leadid
            ORDER BY ABS(EXTRACT(EPOCH FROM (mql.MQL_date - a.activitydate)))
        ) AS rn
    FROM mql_date mql
    JOIN marketo.activities a 
        ON mql.leadid = a.leadid
    WHERE (
        (a.activitytypeid = '46' 
         AND a.activitydate <= mql.MQL_date
         AND (a.description LIKE 'Clicked%' OR a.description LIKE 'Registered%'))
        OR 
        (a.activitytypeid = '44'
         AND a.activitydate BETWEEN mql.MQL_date - INTERVAL '2 HOURS' AND mql.MQL_date + INTERVAL '2 HOURS'
         AND a.attributes LIKE '%"New Status":"Registered"%')
        OR
        (a.activitytypeid = '42'
         AND a.activitydate BETWEEN mql.MQL_date - INTERVAL '2 HOURS' AND mql.MQL_date + INTERVAL '2 HOURS'
         AND a.attributes LIKE '%Registered%')
    )
    AND mql.categorized_reason IN ('Event - Pax8 Event Registered action Change Score', 'Event - Registration action Change Score')
),
combined_results AS (
SELECT
    mql.leadid,
    mql.MQL_date,
    mql.categorized_reason,
    mql.MQL_Reason_Medium,
    mql.new_lead_score,
    mql.old_lead_score,
    bv.Event_Attended AS iCap_Event_Attended,
    ic.iCap_Interest,
    CASE
      WHEN LOWER(TRIM(ic.iCap_Interest)) IN ('change of channel', 'upsell / cross-sell', 'demo', 'partner sign-up') THEN 'Hot Event Lead'
      WHEN LOWER(TRIM(ic.iCap_Interest)) IN ('marketplace demo', 'pax8 - other') THEN 'Warm Event Lead'
      WHEN LOWER(TRIM(ic.iCap_Interest)) IN ('support - pax8', 'account team issue') THEN 'Automation'
      ELSE 'Other'
    END AS interest_category,
    'Industry Event' AS mql_type,
    bv.Event_Attended AS Attended_Event_Name,
    NULL AS attended_event_date,
    NULL AS form_name,
    NULL AS source,
    NULL AS medium,
    NULL AS campaign,
    NULL AS campaign_id,
    NULL AS raw_source,
    NULL AS raw_medium,
    NULL AS raw_campaign,
    'Hot Lead' AS source_type
FROM mql_date mql
LEFT JOIN booth_visits bv ON mql.leadid = bv.leadid AND bv.rn = 1
LEFT JOIN icap_interests ic ON mql.leadid = ic.leadid AND ic.rn = 1
WHERE mql.categorized_reason = 'Event - Industry Event Hot Lead action Change Score'
  UNION ALL
  SELECT
    mql.leadid,
    mql.MQL_date,
    mql.categorized_reason,
    mql.MQL_Reason_Medium,
    mql.new_lead_score,
    mql.old_lead_score,
    NULL AS iCap_Event_Attended,
    NULL AS iCap_Interest,
    'Channel Event' AS interest_category,
    'Channel Event' AS mql_type,
    CASE 
      WHEN ae.attended_event_date IS NOT NULL 
           AND ABS(EXTRACT(EPOCH FROM (mql.MQL_date - ae.attended_event_date)))/86400 <= 2 
      THEN ae.Attended_Event_Name
      ELSE NULL
    END AS Attended_Event_Name,
    CASE 
      WHEN ae.attended_event_date IS NOT NULL 
           AND ABS(EXTRACT(EPOCH FROM (mql.MQL_date - ae.attended_event_date)))/86400 <= 2 
      THEN ae.attended_event_date
      ELSE NULL
    END AS attended_event_date,
    NULL AS form_name,
    NULL AS source,
    NULL AS medium,
    NULL AS campaign,
    NULL AS campaign_id,
    NULL AS raw_source,
    NULL AS raw_medium,
    NULL AS raw_campaign,
    'Channel Event Attended' AS source_type
  FROM mql_date mql
  LEFT JOIN attended_events ae ON mql.leadid = ae.leadid AND ae.rn = 1
  WHERE mql.categorized_reason IN ('Event - Pax8 Event Attended action Change Score')
  UNION ALL
  -- New union for Industry Event Attended categorized reasons
  SELECT
    mql.leadid,
    mql.MQL_date,
    mql.categorized_reason,
    mql.MQL_Reason_Medium,
    mql.new_lead_score,
    mql.old_lead_score,
    NULL AS iCap_Event_Attended,
    NULL AS iCap_Interest,
    'Industry Event' AS interest_category,
    'Industry Event' AS mql_type,
    CASE
      WHEN ae.attended_event_date IS NOT NULL 
           AND ABS(EXTRACT(EPOCH FROM (mql.MQL_date - ae.attended_event_date)))/86400 <= 2 
      THEN ae.Attended_Event_Name
      ELSE NULL
    END AS Attended_Event_Name,
    CASE
      WHEN ae.attended_event_date IS NOT NULL 
           AND ABS(EXTRACT(EPOCH FROM (mql.MQL_date - ae.attended_event_date)))/86400 <= 2 
      THEN ae.attended_event_date
      ELSE NULL
    END AS attended_event_date,
    NULL AS form_name,
    NULL AS source,
    NULL AS medium,
    NULL AS campaign,
    NULL AS campaign_id,
    NULL AS raw_source,
    NULL AS raw_medium,
    NULL AS raw_campaign,
    'Industry Event Attended' AS source_type
  FROM mql_date mql
  LEFT JOIN attended_events ae ON mql.leadid = ae.leadid AND ae.rn = 1
  WHERE mql.categorized_reason IN ('Event - Industry Event Attended action Change Score')
  UNION ALL
  SELECT
    ff.leadid,
    ff.MQL_date,
    ff.categorized_reason,
    ff.MQL_Reason_Medium,
    ff.new_lead_score,
    ff.old_lead_score,
    NULL AS iCap_Event_Attended,
    NULL AS iCap_Interest,
    'Contact Request' AS interest_category,
    'Contact Request' AS mql_type,
    NULL AS Attended_Event_Name,
    NULL AS attended_event_date,
    ff.form_name,
    ff.source,
    ff.medium,
    ff.campaign,
    CASE
      WHEN ff.campaign LIKE '2022%' OR ff.campaign LIKE '2023%' OR ff.campaign LIKE '2024%' THEN ff.campaign
      WHEN ff.campaign ~ '^[0-9]' THEN SUBSTRING(ff.campaign, 1, 4)
      ELSE ff.campaign
    END AS campaign_id,
    ff.raw_source,
    ff.raw_medium,
    ff.raw_campaign,
    'Contact Request' AS source_type
  FROM form_fill ff
  UNION ALL
  SELECT
    cv.leadid,
    cv.MQL_date,
    cv.categorized_reason,
    cv.MQL_Reason_Medium,
    cv.new_lead_score,
    cv.old_lead_score,
    NULL AS iCap_Event_Attended,
    NULL AS iCap_Interest,
    'Accumulated Activity' AS interest_category,
    'Accumulated Activity' AS mql_type,
    NULL AS Attended_Event_Name,
    NULL AS attended_event_date,
    NULL AS form_name,
    cv.source,
    cv.medium,
    cv.campaign,
    CASE
      WHEN cv.campaign LIKE '2022%' OR cv.campaign LIKE '2023%' OR cv.campaign LIKE '2024%' THEN cv.campaign
      WHEN cv.campaign ~ '^[0-9]' THEN SUBSTRING(cv.campaign, 1, 4)
      ELSE cv.campaign
    END AS campaign_id,
    cv.raw_source,
    cv.raw_medium,
    cv.raw_campaign,
    'Accumulated Activity - Web' AS source_type
  FROM campaign_visits cv
  UNION ALL
  SELECT
    ec.leadid,
    ec.MQL_date,
    ec.categorized_reason,
    ec.MQL_Reason_Medium,
    ec.new_lead_score,
    ec.old_lead_score,
    NULL AS iCap_Event_Attended,
    NULL AS iCap_Interest,
    'Accumulated Activity' AS interest_category,
    'Accumulated Activity' AS mql_type,
    NULL AS Attended_Event_Name,
    NULL AS attended_event_date,
    NULL AS form_name,
    ec.source,
    ec.medium,
    ec.campaign,
    CASE
      WHEN ec.campaign LIKE '2022%' OR ec.campaign LIKE '2023%' OR ec.campaign LIKE '2024%' THEN ec.campaign
      WHEN ec.campaign ~ '^[0-9]' THEN SUBSTRING(ec.campaign, 1, 4)
      ELSE ec.campaign
    END AS campaign_id,
    ec.raw_source,
    ec.raw_medium,
    ec.raw_campaign,
    'Accumulated Activity  - Email' AS source_type
  FROM email_click ec
  UNION ALL
  SELECT
    ia.leadid,
    ia.MQL_date,
    ia.categorized_reason,
    ia.MQL_Reason_Medium,
    ia.new_lead_score,
    ia.old_lead_score,
    NULL AS iCap_Event_Attended,
    NULL AS iCap_Interest,
    'Accumulated Activity' AS interest_category,
    'Accumulated Activity' AS mql_type,
    NULL AS Attended_Event_Name,
    NULL AS attended_event_date,
    NULL AS form_name,
    NULL AS source,
    NULL AS medium,
    NULL AS campaign,
    NULL AS campaign_id,
    NULL AS raw_source,
    NULL AS raw_medium,
    NULL AS raw_campaign,
    'Accumulated Activity - Others' AS source_type
  FROM cumulative_score_activities ia
  UNION ALL
  SELECT
    bm.leadid,
    bm.MQL_date,
    bm.categorized_reason,
    bm.MQL_Reason_Medium,
    bm.new_lead_score,
    bm.old_lead_score,
    NULL AS iCap_Event_Attended,
    NULL AS iCap_Interest,
    'Beyond' AS interest_category,
    'Beyond' AS mql_type,
    bm.Attended_Event_Name,
    bm.attended_event_date,
    NULL AS form_name,
    NULL AS source,
    NULL AS medium,
    NULL AS campaign,
    NULL AS campaign_id,
    NULL AS raw_source,
    NULL AS raw_medium,
    NULL AS raw_campaign,
    'Beyond' AS source_type
  FROM beyond_mql bm
  UNION ALL
  SELECT
    um.leadid,
    um.MQL_date,
    um.categorized_reason,
    um.MQL_Reason_Medium,
    um.new_lead_score,
    um.old_lead_score,
    NULL AS iCap_Event_Attended,
    NULL AS iCap_Interest,
    um.Interest_Category,
    'Program Enrollment' AS mql_type,
    NULL AS Attended_Event_Name,
    NULL AS attended_event_date,
    NULL AS form_name,
    NULL AS source,
    NULL AS medium,
    NULL AS campaign,
    NULL AS campaign_id,
    NULL AS raw_source,
    NULL AS raw_medium,
    NULL AS raw_campaign,
    'Program Enrollment' AS source_type
  FROM program_enrollment_mqls um
  UNION ALL
  SELECT
    um.leadid,
    um.MQL_date,
    'Merged Lead' AS categorized_reason,
    'Merged Lead' AS MQL_Reason_Medium,
    um.new_lead_score,
    um.old_lead_score,
    NULL AS iCap_Event_Attended,
    NULL AS iCap_Interest,
    'Undefined' AS interest_category,
    'Undefined' AS mql_type,
    NULL AS Attended_Event_Name,
    NULL AS attended_event_date,
    NULL AS form_name,
    NULL AS source,
    NULL AS medium,
    NULL AS campaign,
    NULL AS campaign_id,
    NULL AS raw_source,
    NULL AS raw_medium,
    NULL AS raw_campaign,
    'Merged Lead' AS source_type
  FROM mql_date um
  WHERE um.categorized_reason = 'Merged Lead'
  UNION ALL
  SELECT
    mql.leadid,
    mql.MQL_date,
    mql.categorized_reason,
    'Partner Signup' AS MQL_Reason_Medium,
    mql.new_lead_score,
    mql.old_lead_score,
    NULL AS iCap_Event_Attended,
    NULL AS iCap_Interest,
    'Partner Signup' AS interest_category,
    'Partner Signup' AS mql_type,
    NULL AS Attended_Event_Name,
    NULL AS attended_event_date,
    NULL AS form_name,
    NULL AS source,
    NULL AS medium,
    NULL AS campaign,
    NULL AS campaign_id,
    NULL AS raw_source,
    NULL AS raw_medium,
    NULL AS raw_campaign,
    'Partner Signup' AS source_type
  FROM mql_date mql
  WHERE mql.categorized_reason IN ('Retro Partner Signup','Form - Partner Sign Up action Change Score')
  UNION ALL
  SELECT
    mql.leadid,
    mql.MQL_date,
    'Web - Clicks from Campaigns action Change Score-PC-2024-Prospect WarmUp Campaign Parent-NA-2124' AS categorized_reason,
    'Web' AS MQL_Reason_Medium,
    mql.new_lead_score,
    mql.old_lead_score,
    NULL AS iCap_Event_Attended,
    NULL AS iCap_Interest,
    'Accumulated Activity' AS interest_category,
    'Accumulated Activity' AS mql_type,
    NULL AS Attended_Event_Name,
    NULL AS attended_event_date,
    NULL AS form_name,
    NULL AS source,
    NULL AS medium,
    NULL AS campaign,
    NULL AS campaign_id,
    NULL AS raw_source,
    NULL AS raw_medium,
    NULL AS raw_campaign,
    'Web Clicks Special' AS source_type
  FROM mql_date mql
  WHERE mql.categorized_reason = 'Web - Clicks from Campaigns action Change Score-PC-2024-Prospect WarmUp Campaign Parent-NA-2124'
  UNION ALL
  -- In combined_results, update the Pax8 Registered section:
  SELECT
    mql.leadid,
    mql.MQL_date,
    mql.categorized_reason,
    mql.MQL_Reason_Medium,
    mql.new_lead_score,
    mql.old_lead_score,
    NULL AS iCap_Event_Attended,
    NULL AS iCap_Interest,
    'Channel Event' AS interest_category,
    'Channel Event' AS mql_type,
    CASE 
      WHEN re.event_registered_date IS NOT NULL
           AND ABS(EXTRACT(EPOCH FROM (mql.MQL_date - re.event_registered_date)))/86400 <= 2
      THEN re.event_registered
      ELSE NULL
    END AS Attended_Event_Name,
    CASE 
      WHEN re.event_registered_date IS NOT NULL
           AND ABS(EXTRACT(EPOCH FROM (mql.MQL_date - re.event_registered_date)))/86400 <= 2
      THEN re.event_registered_date
      ELSE NULL
    END AS attended_event_date,
    NULL AS form_name,
    re.source,
    re.medium,
    re.campaign,
    re.campaign_id,
    NULL AS raw_source,
    NULL AS raw_medium,
    NULL AS raw_campaign,
    'Pax8 Registered' AS source_type
  FROM mql_date mql
  LEFT JOIN registered_events re
    ON mql.leadid = re.leadid AND re.rn = 1
  WHERE mql.categorized_reason IN ('Event - Pax8 Event Registered action Change Score', 'Event - Registration action Change Score')
),
SignedProspects AS (
   SELECT 
       a.activitydate AS signed_date,
       leadid 
   FROM marketo.activities a
   WHERE a.activitytypeid = '13'
     AND newvalue = 'Signed'
     AND attributes ILIKE '%Prospect Lifecycle%'
),
ProspectSignedDates AS (
   SELECT
       leadid,
       MIN(signed_date) AS signed_date
   FROM SignedProspects
   GROUP BY leadid
)
SELECT
   cs.leadid,
   cs.MQL_date::date,
   REPLACE(
       REPLACE(cs.categorized_reason,
       'Event - Pax8 Event Registered action Change Score', 'Channel Event Registered'),
       'Event - Industry Event Attended action Change Score', 'Industry Event Attended'
   ) AS categorized_reason,
   REPLACE(
       REPLACE(cs.mql_type, 'Pax8 Event', 'Channel Event'),
       'Industry Event', 'Industry Event (Attendance and Booth Scans)'
   ) AS mql_type,
   cs.MQL_Reason_Medium,
   cs.new_lead_score,
   cs.old_lead_score,
   cs.iCap_Event_Attended,
   cs.iCap_Interest,
   cs.interest_category,
   cs.Attended_Event_Name,
   cs.attended_event_date,
   cs.form_name,
   cs.source,
   cs.medium,
   cs.campaign,
   case
	   -- 1. If Attended_Event_Name exists, take the last 4 characters
       WHEN cs.Attended_Event_Name IS NOT NULL
       THEN RIGHT(cs.Attended_Event_Name, 4)
       -- 2. Original logic if Attended_Event_Name is NULL
       WHEN cs.campaign_id ~ '^[0-9]{4}'
            AND cs.campaign_id NOT LIKE '2022%'
            AND cs.campaign_id NOT LIKE '2023%'
            AND cs.campaign_id NOT LIKE '2024%' THEN cs.campaign_id
       WHEN cs.campaign_id IS NULL THEN NULL
       ELSE '0000' -- Original default
   END AS campaign_id,
   CASE
       WHEN cs.campaign = '2411_security_why_pax8_campaign_2024' THEN '2024 Security Why Pax8 Campaign'
       WHEN cs.campaign = 'microsoft_ai_readiness_productivity_campaign_2024' THEN '2024 Microsoft AI Readiness Campaign'
       WHEN cs.campaign ILIKE 'always_on_2022_nordics_search_google%ads_conversions_pure%' THEN '2022 Always On Search Campaign-Nordics'
       WHEN cs.campaign ILIKE 'always_on_2022_uk_search_google%ads_conversions_brand%' THEN '2022 Always On Search Campaign-UK'
       WHEN cs.campaign = 'microsoft_why_pax8_campaign_2024' THEN '2024 Microsoft Why Pax8 Campaign'
       WHEN cs.campaign ILIKE 'always_on_2023_dach_search_google%ads_conversions_brand' THEN '2023 Always On Search Campaign-DACH'
       WHEN cs.campaign = 'continuity_campaign_na_2023' THEN '2023 Continuity Campaign-NA'
       WHEN cs.campaign ILIKE 'always_on_2022_nordics_search_google%ads_conversions_adobe' THEN '2022 Always On Adobe Campaign-Nordics'
       WHEN cs.campaign ILIKE 'always_on_2022_uk_search_google%ads_conversions_adobe' THEN '2022 Always On Adobe Campaign-UK'
       WHEN cs.campaign = '2022_sep_global_brand_campaign' THEN '2022 September Global Brand Campaign'
       WHEN cs.campaign = '2023_february_why_pax8' THEN '2023 February Why Pax8 Campaign'
       WHEN cs.campaign = 'pax8_website' THEN 'Pax8 Website Campaign'
       WHEN cs.campaign = 'thoughtleadership' THEN 'Thought Leadership Campaign'
       WHEN cs.campaign = 'beyond_en_na_all_2024' THEN '2024 Beyond Campaign-NA'
       WHEN cs.campaign = 'legacy_to_nce_migration_campaign_uk_2023' THEN '2023 Legacy Migration Campaign-UK'
       WHEN cs.campaign = 'crowdstrike_launch_campaign_2024' THEN '2024 Crowdstrike Launch Campaign'
       WHEN cs.campaign = 'beyond_emea_2024' THEN '2024 Beyond Campaign-EMEA'
       WHEN cs.campaign = 'organic' THEN 'Organic'
       WHEN cs.campaign IS NULL THEN NULL
       ELSE dc.campaign_name
   END AS campaign_name,
   psd.signed_date::date,
   l.sfdcaccountid
FROM combined_results cs
LEFT JOIN mart_marketing.dim_campaign dc
   ON dc.campaign_id = cs.campaign_id
   AND dc.is_current = true
   AND dc.campaign_source_system = 'Marketo'
LEFT JOIN marketo.leads l
   ON l.id = cs.leadid
LEFT JOIN ProspectSignedDates psd
   ON psd.leadid = cs.leadid
WHERE (l.email IS NULL OR l.email NOT LIKE '%@pax8.com')
AND (l.istestrecord IS NULL OR l.istestrecord IS NOT TRUE);