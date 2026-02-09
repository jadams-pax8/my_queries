with records as (
with partners as (
select 
*
from (
select
    dp.partner_key,
    dp.partner_id,
    dp.partner_uuid,
    dp.partner_name,
    dp.partner_segment,
    dp.partner_potential_segment,
    dp.partner_industry,
    dp.partner_billing_country,
    dp.partner_revenue_tier_description as voyager_tier,
    dp.partner_created_date,
    att.partner_attr_name,
    att.partner_attr_value
from dwh.dim_partner dp
join dwh.dim_partner_attribute att on dp.partner_uuid = att.partner_uuid
where 
    partner_is_test = false 
    and is_current = true
    and partner_is_deleted IS FALSE
) pivot (
  max(partner_attr_value)
  for partner_attr_name in
  ('salesforce_account_id', 'salesforce_cam_user_id')
)),

mkto as (
SELECT
    l.createdat::date AS created_date, 
    l.id, 
    l.lifecycle_status__c,
    l.sfdctype,
    l.contact_recordtype_name__c,
    CASE
      WHEN l.sfdctype = 'Contact'
           AND l.contact_recordtype_name__c = 'Partner'
        THEN 'Partner'
      WHEN (l.sfdctype = 'Contact'
             AND l.contact_recordtype_name__c = 'Prospect')
           OR (l.sfdctype = 'Contact'
             AND l.contact_recordtype_name__c IS NULL)
             OR (l.sfdctype = 'Contact'
             AND l.contact_recordtype_name__c = 'Customer')
           OR l.sfdctype = 'Lead'
           OR l.sfdctype IS NULL
        THEN 'Prospect'
      ELSE l.contact_recordtype_name__c
    END AS sfdctype_updated, 
    l.country, 
    l.company, 
    l.email, 
    l.mktoname, 
    l.contact_role__c AS user_role, 
    l.behaviorscore, 
    l.sfdcaccountid, 
    l.sfdcleadid, 
    l.sfdcleadownerid, 
    l.leadsource, 
    l.partner_segmentation__c, 
    l.first_utm_source__c, 
    l.first_utm_campaign__c, 
    l.last_utm_source__c, 
    l.last_utm_campaign__c, 
    l.unsubscribed, 
    l.globallysuppressed,
    l.istestrecord
FROM marketo.leads l
),

joined as (
select
*
from mkto m 
left join partners p on p.salesforce_account_id = m.sfdcaccountid
)

select
id as leadid,
sfdctype,
contact_recordtype_name__c,
sfdctype_updated as record_type,
company as account_name,
email as email_address,
mktoname as contact_name,
partner_segmentation__c as partner_segmentation,
voyager_tier,
salesforce_account_id,
country,
partner_created_date,
partner_key,
partner_id,
partner_uuid
from joined
),

mqls as (
    -- Full optimized query example for Amazon Redshift
WITH
  -- Optimization 1: Filter leads at the very beginning of the query.
  -- This CTE selects only the leads we want to analyze, reducing the dataset for all subsequent operations.
  filtered_leads AS (
    SELECT id, sfdcaccountid
    FROM marketo.leads
    WHERE email NOT LIKE '%@pax8.com'
      AND (istestrecord IS NULL OR istestrecord IS NOT TRUE)
  ),
  -- 1. Identify all potential MQL activities and assign a row number to deduplicate them.
  -- This handles cases where the same MQL event is logged with both activitytypeid 13 and 22.
  raw_base_activities AS (
    SELECT
      a.leadid,
      a.activitydate,
      a.marketoguid,
      a.reason,
      a.newvalue,
      a.oldvalue,
      a.activitytypeid,
      -- Partition by lead and the date of the activity to find duplicates on the same day.
      -- Order by activitytypeid to predictably pick '13' over '22' if both exist.
      ROW_NUMBER() OVER(PARTITION BY a.leadid, a.activitydate::date, a.reason ORDER BY a.activitytypeid) as rn
    FROM marketo.activities a
    -- By joining with filtered_leads first, we ensure all subsequent processing is done only on valid leads.
    JOIN filtered_leads l ON a.leadid = l.id
    WHERE a.primaryattributevalue = 'Behavior Score'
      AND a.activitytypeid IN ('13', '22') -- Widen filter to include both relevant activity types
      AND TRY_CAST(a.newvalue AS INTEGER) >= 30
      AND (TRY_CAST(a.oldvalue AS INTEGER) < 30 OR a.oldvalue IS NULL)
  ),
  -- Optimization 2: Avoid re-calculating the complex CASE statement.
  -- This CTE calculates 'categorized_reason' once.
  categorized_activities AS (
    SELECT
      leadid,
      activitydate,
      marketoguid,
      reason,
      newvalue,
      oldvalue,
      TRY_CAST(newvalue AS INTEGER) AS new_lead_score,
      TRY_CAST(oldvalue AS INTEGER) AS old_lead_score,
      CASE
        -- New specific reasons for Accumulated Activity. Order is important (most specific first).
        WHEN reason LIKE '%Web - Content Syndication Resource Download%' THEN 'Web - Content Syndication Resource Download'
        WHEN reason LIKE '%Web - Case Study - PARTNER%' THEN 'Web - Case Study - PARTNER'
        WHEN reason LIKE '%Web - Case Study - PROSPECT%' THEN 'Web - Case Study - PROSPECT'
        WHEN reason LIKE '%Web - Case Study%' THEN 'Web - Case Study'
        WHEN reason LIKE '%Web - Resource Downloaded - PARTNER%' THEN 'Web - Resource Downloaded - PARTNER'
        WHEN reason LIKE '%Web - Resource Downloaded - PROSPECT%' THEN 'Web - Resource Downloaded - PROSPECT'
        WHEN reason LIKE '%Web - Resource Downloaded%' THEN 'Web - Resource Downloaded'
        WHEN reason LIKE '%Web - Searches Marketplace - PARTNER%' THEN 'Web - Searches Marketplace - PARTNER'
        WHEN reason LIKE '%Web - Searches Marketplace - PROSPECT%' THEN 'Web - Searches Marketplace - PROSPECT'
        WHEN reason LIKE 'Web - Searches Marketplace%' THEN 'Web - Searches Marketplace'
        WHEN reason LIKE '%List Import - Content Syndication%' THEN 'List Import - Content Syndication'
        WHEN reason LIKE '%Content Syndication - Engagement%' THEN 'Content Syndication - Engagement'
        WHEN reason LIKE '%Web - Content Syndication%' THEN 'Web - Content Syndication'
        WHEN reason LIKE '%Email - Clicks Link in Email%' THEN 'Email - Clicks Link in Email'
        WHEN reason LIKE '%Email - Exclaimer Link%' THEN 'Email - Exclaimer Link'
        WHEN reason LIKE '%Form - Person Created%' THEN 'Form - Person Created'
        WHEN reason LIKE '%Form - New Person Created%' THEN 'Form - New Person Created'
        WHEN reason LIKE '%Web - Campaign Visits%' THEN 'Web - Campaign Visits'
        WHEN reason LIKE '%Web - Clicks from Campaigns%' THEN 'Web - Clicks from Campaigns'
        WHEN reason LIKE '%Web - Multiple Pages in 1 Day%' THEN 'Web - Multiple Pages in 1 Day'
        WHEN reason LIKE '%Form - Gated Download%' THEN 'Form - Gated Download'
        WHEN reason LIKE '%Web - Searches Vendors%' THEN 'Web - Searches Vendors'
        WHEN reason LIKE '%Web - Visits Key Webpages%' THEN 'Web - Visits Key Webpages'
        WHEN reason LIKE '%ZZ-Firmographic-MPN%' THEN 'ZZ-Firmographic-MPN'
        -- Existing logic
        WHEN reason LIKE '%Partner Lifecycle%' THEN SUBSTRING(reason FROM POSITION('Partner Lifecycle' IN reason))
        WHEN reason LIKE '%Prospect Lifecycle%' THEN SUBSTRING(reason FROM POSITION('Prospect Lifecycle' IN reason))
        WHEN reason LIKE '%Email%' THEN SUBSTRING(reason FROM POSITION('Email' IN reason))
        WHEN reason LIKE '%Event%' THEN SUBSTRING(reason FROM POSITION('Event' IN reason))
        WHEN reason LIKE '%Form%' THEN SUBSTRING(reason FROM POSITION('Form' IN reason))
        WHEN reason LIKE '%Web%' THEN SUBSTRING(reason FROM POSITION('Web' IN reason))
        WHEN LOWER(reason) = 'merge (leaddb)' THEN 'Merged Lead'
        WHEN reason LIKE 'Changed by Smart Campaign OP-Scoring%Retro Partner Sign Up action Change Score' THEN 'Retro Partner Signup'
        WHEN reason = 'Changed by Smart Campaign PC-2024-Prospect WarmUp Campaign Parent-NA-2124.SC-07-Manual MQL Pilot action Change Score'
             THEN 'Web - Clicks from Campaigns action Change Score-PC-2024-Prospect WarmUp Campaign Parent-NA-2124'
        WHEN reason = 'Changed by Smart Campaign OP-Scoring-EMEA-2094.ZZ-Firmographic-MPN action Change Score'
             THEN 'Web - Clicks from Campaigns action Change Score'
        WHEN reason LIKE '%Manual%' THEN SUBSTRING(reason FROM POSITION('Manual' IN reason))
        ELSE reason
      END AS categorized_reason
    FROM raw_base_activities
    WHERE rn = 1 -- This is the crucial deduplication step
  ),
  -- 2. Filter for unique MQLs on the pre-calculated 'categorized_reason'.
  base_activities AS (
    SELECT *
    FROM categorized_activities
    -- Exclude rows having any undesired reason values by filtering on the computed column.
    WHERE categorized_reason NOT IN (
       'Partner Lifecycle.Z07-Reset MQL action Change Score',
       'Prospect Lifecycle.07-Reset MQL action Change Score',
       'Prospect Lifecycle.Z07-Reset MQL action Change Score',
       'Manual MQL Pilot action Change Score',
       'Manual person edit',
       'Merged Lead'
    )
  ),
  -- 3. Build the main MQL set (no ORDER BY needed here)
  mql_date AS (
    SELECT
      leadid,
      activitydate AS MQL_date,
      marketoguid,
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
  -- 4. Other CTEs use mql_date and join only to already–filtered activities.
  booth_visits AS (
    SELECT
      mql.leadid,
      mql.marketoguid,
      mql.MQL_date,
      a.primaryattributevalue AS Event_Attended,
      a.newvalue,
      a.activitydate AS booth_visit_date,
      ROW_NUMBER() OVER (
         PARTITION BY mql.marketoguid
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
      mql.marketoguid,
      mql.MQL_date,
      a.newvalue AS iCap_Interest,
      a.activitydate AS icap_interest_date,
      ROW_NUMBER() OVER (
         PARTITION BY mql.marketoguid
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
      mql.marketoguid,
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
        ELSE NULL::TIMESTAMP
      END AS attended_event_date,
      ROW_NUMBER() OVER (
         PARTITION BY mql.marketoguid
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
         'Event - Industry Event Attended action Change Score'
    )
   UNION ALL
    -- Updated logic for Pax8 Event Attended
    SELECT
      leadid,
      marketoguid,
      MQL_date,
      categorized_reason,
      Attended_Event_Name,
      attended_event_date,
      ROW_NUMBER() OVER (PARTITION BY marketoguid ORDER BY priority, closeness) AS rn
    FROM (
        -- MQL LifeCycle V2 New Priority Logic: Find the latest 'MQL Type Details' on the same day as the MQL.
        SELECT
            mql.leadid,
            mql.marketoguid,
            mql.MQL_date,
            mql.categorized_reason,
            a.newvalue AS Attended_Event_Name,
            a.activitydate AS attended_event_date,
            1 AS priority, -- This is the top priority logic
            -- Rank to get the latest activity of the day
            ROW_NUMBER() OVER (PARTITION BY mql.marketoguid ORDER BY a.activitydate DESC) as rn_activity,
            0 as closeness
        FROM mql_date mql
        JOIN marketo.activities a ON mql.leadid = a.leadid
        WHERE mql.categorized_reason = 'Event - Pax8 Event Attended action Change Score'
          AND mql.MQL_date >= '2025-08-05'
          AND a.primaryattributevalue = 'MQL Type Details'
          AND a.newvalue LIKE 'EV-%'
          AND a.activitydate::date = mql.MQL_date::date
        UNION ALL
        -- Fallback Logic: Use the old method for MQLs before the date or if the new logic fails.
        SELECT
            mql.leadid,
            mql.marketoguid,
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
              ELSE NULL::TIMESTAMP
            END AS attended_event_date,
            2 AS priority, -- This is the fallback logic
            NULL as rn_activity,
            ABS(EXTRACT(EPOCH FROM (mql.MQL_date - a.activitydate))) as closeness
        FROM mql_date mql
        LEFT JOIN marketo.activities a
          ON mql.leadid = a.leadid
             AND a.primaryattributevalue LIKE 'EV-%'
             AND a.activitydate <= mql.MQL_date
        WHERE mql.categorized_reason = 'Event - Pax8 Event Attended action Change Score'
    ) AS sub
    -- Filter to use the highest priority logic that returns a result
    WHERE (priority = 1 AND rn_activity = 1) OR priority = 2
  ),
  pre_mql_form_fill_activities AS (
    SELECT
      mql.leadid,
      a.activitydate AS form_fill_date,
      mql.MQL_date,
      mql.marketoguid,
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
         PARTITION BY mql.marketoguid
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
    *,
    ROW_NUMBER() OVER (
      PARTITION BY marketoguid
      ORDER BY
        -- Prefer rows with UTMs first, then fallback priority, then recency
        utm_rank ASC,
        priority ASC,
        activity_date DESC
    ) as row_num
  FROM (
    -- Priority 1: Standard logic (visit with UTMs within 1 day)
    SELECT
      mql.leadid,
      a.activitydate AS activity_date,
      mql.MQL_date,
      mql.marketoguid,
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
      1 AS priority,
      CASE WHEN a.queryparameters ILIKE '%utm_campaign=%' THEN 0 ELSE 1 END AS utm_rank
    FROM mql_date mql
    JOIN marketo.activities a ON mql.leadid = a.leadid
    LEFT JOIN marketo.activity_types at2 ON at2.id = a.activitytypeid
    WHERE mql.categorized_reason IN ('Web - Clicks from Campaigns', 'Web - Campaign Visits')
      AND a.activitytypeid = '1'
      AND a.activitydate BETWEEN mql.MQL_date - INTERVAL '1 DAY' AND mql.MQL_date
    UNION ALL
    -- Priority 2: Fallback logic (match MRC+MTD, then find UTM activity by that key)
    SELECT
      mql.leadid,
      utm_activity.activitydate AS activity_date,
      mql.MQL_date,
      mql.marketoguid,
      mql.categorized_reason,
      mql.MQL_Reason_Medium,
      mql.new_lead_score,
      mql.old_lead_score,
      utm_activity.queryparameters,
      REGEXP_SUBSTR(utm_activity.queryparameters, 'utm_source=([^&]+)', 1, 1, 'e') AS raw_source,
      REGEXP_SUBSTR(utm_activity.queryparameters, 'utm_medium=([^&]+)', 1, 1, 'e') AS raw_medium,
      REGEXP_SUBSTR(utm_activity.queryparameters, 'utm_campaign=([^&]+)', 1, 1, 'e') AS raw_campaign,
      COALESCE(NULLIF(REGEXP_SUBSTR(utm_activity.queryparameters, 'utm_source=([^&]+)', 1, 1, 'e'), ''), 'organic') AS source,
      COALESCE(NULLIF(REGEXP_SUBSTR(utm_activity.queryparameters, 'utm_medium=([^&]+)', 1, 1, 'e'), ''), 'organic') AS medium,
      COALESCE(NULLIF(REGEXP_SUBSTR(utm_activity.queryparameters, 'utm_campaign=([^&]+)', 1, 1, 'e'), ''), 'organic') AS campaign,
      utm_activity.activitytypeid,
      NULL as name,
      NULL as description,
      2 AS priority,
      0 AS utm_rank
    FROM mql_date mql
    JOIN marketo.activities mrc
      ON mql.leadid = mrc.leadid
     AND mrc.primaryattributevalue = 'MQL Most Recent Campaign'
     AND mrc.activitydate BETWEEN mql.MQL_date - INTERVAL '1 DAY' AND mql.MQL_date
    JOIN marketo.activities mtd
      ON mql.leadid = mtd.leadid
     AND mtd.primaryattributevalue = 'MQL Type Details'
     AND mtd.newvalue = mrc.newvalue
     AND mtd.activitydate BETWEEN mql.MQL_date - INTERVAL '1 DAY' AND mql.MQL_date
    JOIN marketo.activities utm_activity
      ON mql.leadid = utm_activity.leadid
     AND utm_activity.primaryattributevalue = mrc.newvalue
     AND utm_activity.queryparameters IS NOT NULL
     AND utm_activity.activitydate BETWEEN mql.MQL_date - INTERVAL '1 DAY' AND mql.MQL_date
    WHERE mql.categorized_reason IN ('Web - Clicks from Campaigns', 'Web - Campaign Visits')
  ) AS combined_visits
  ),
  campaign_visits AS (
    SELECT * FROM campaign_web_visits
    WHERE row_num = 1
  ),
    email_clicks AS (
    SELECT
      *,
      ROW_NUMBER() OVER (
        PARTITION BY marketoguid
        ORDER BY utm_rank ASC, priority ASC, activity_date DESC
      ) AS row_num
    FROM (
      -- Priority 1: Direct email clicks (11/46) within 1 day
      SELECT
        mql.leadid,
        a.activitydate AS activity_date,
        mql.MQL_date,
        mql.marketoguid,
        mql.categorized_reason,
        mql.MQL_Reason_Medium,
        mql.new_lead_score,
        mql.old_lead_score,
        a.primaryattributevalue,
        a.link,
        CASE
          WHEN a.activitytypeid = '11' THEN a.link
          WHEN a.activitytypeid = '46' THEN REGEXP_SUBSTR(a.description, 'Link: (https?://[^\\s]+)', 1, 1, 'e')
        END AS effective_link,
        NULL AS campaign_id_override,
        REGEXP_SUBSTR(
          CASE
            WHEN a.activitytypeid = '11' THEN a.link
            WHEN a.activitytypeid = '46' THEN REGEXP_SUBSTR(a.description, 'Link: (https?://[^\\s]+)', 1, 1, 'e')
          END, 'utm_source=([^&]+)', 1, 1, 'e'
        ) AS raw_source,
        REGEXP_SUBSTR(
          CASE
            WHEN a.activitytypeid = '11' THEN a.link
            WHEN a.activitytypeid = '46' THEN REGEXP_SUBSTR(a.description, 'Link: (https?://[^\\s]+)', 1, 1, 'e')
          END, 'utm_medium=([^&]+)', 1, 1, 'e'
        ) AS raw_medium,
        REGEXP_SUBSTR(
          CASE
            WHEN a.activitytypeid = '11' THEN a.link
            WHEN a.activitytypeid = '46' THEN REGEXP_SUBSTR(a.description, 'Link: (https?://[^\\s]+)', 1, 1, 'e')
          END, 'utm_campaign=([^&]+)', 1, 1, 'e'
        ) AS raw_campaign,
        COALESCE(NULLIF(REGEXP_SUBSTR(
          CASE
            WHEN a.activitytypeid = '11' THEN a.link
            WHEN a.activitytypeid = '46' THEN REGEXP_SUBSTR(a.description, 'Link: (https?://[^\\s]+)', 1, 1, 'e')
          END, 'utm_source=([^&]+)', 1, 1, 'e'), ''), 'organic') AS source,
        COALESCE(NULLIF(REGEXP_SUBSTR(
          CASE
            WHEN a.activitytypeid = '11' THEN a.link
            WHEN a.activitytypeid = '46' THEN REGEXP_SUBSTR(a.description, 'Link: (https?://[^\\s]+)', 1, 1, 'e')
          END, 'utm_medium=([^&]+)', 1, 1, 'e'), ''), 'organic') AS medium,
        COALESCE(NULLIF(REGEXP_SUBSTR(
          CASE
            WHEN a.activitytypeid = '11' THEN a.link
            WHEN a.activitytypeid = '46' THEN REGEXP_SUBSTR(a.description, 'Link: (https?://[^\\s]+)', 1, 1, 'e')
          END, 'utm_campaign=([^&]+)', 1, 1, 'e'), ''), 'organic') AS campaign,
        a.activitytypeid,
        at2.name,
        at2.description,
        1 AS priority,
        CASE
          WHEN (CASE
                  WHEN a.activitytypeid = '11' THEN a.link
                  WHEN a.activitytypeid = '46' THEN REGEXP_SUBSTR(a.description, 'Link: (https?://[^\\s]+)', 1, 1, 'e')
                END) ILIKE '%utm_campaign=%' THEN 0 ELSE 1
        END AS utm_rank
      FROM mql_date mql
      JOIN marketo.activities a ON mql.leadid = a.leadid
      LEFT JOIN marketo.activity_types at2 ON at2.id = a.activitytypeid
      WHERE mql.categorized_reason = 'Email - Clicks Link in Email'
        AND a.activitydate BETWEEN mql.MQL_date - INTERVAL '1 DAY' AND mql.MQL_date
        AND (a.activitytypeid = '11' OR (a.activitytypeid = '46' AND a.description LIKE 'Clicked Link in Email:%'))
      UNION ALL
      -- Priority 2a: Fallback with UTMs via matched MRC=MTD key (±5 minutes)
      SELECT
        mql.leadid,
        utm_activity.activitydate AS activity_date,
        mql.MQL_date,
        mql.marketoguid,
        mql.categorized_reason,
        mql.MQL_Reason_Medium,
        mql.new_lead_score,
        mql.old_lead_score,
        mrc.primaryattributevalue,
        NULL AS link,
        NULL AS effective_link,
        CAST(REGEXP_SUBSTR(mrc.newvalue, '-(\\d{4})[\\.-]', 1, 1, 'e') AS VARCHAR) AS campaign_id_override,
        REGEXP_SUBSTR(utm_activity.queryparameters, 'utm_source=([^&]+)', 1, 1, 'e') AS raw_source,
        REGEXP_SUBSTR(utm_activity.queryparameters, 'utm_medium=([^&]+)', 1, 1, 'e') AS raw_medium,
        REGEXP_SUBSTR(utm_activity.queryparameters, 'utm_campaign=([^&]+)', 1, 1, 'e') AS raw_campaign,
        COALESCE(NULLIF(REGEXP_SUBSTR(utm_activity.queryparameters, 'utm_source=([^&]+)', 1, 1, 'e'), ''), 'organic') AS source,
        COALESCE(NULLIF(REGEXP_SUBSTR(utm_activity.queryparameters, 'utm_medium=([^&]+)', 1, 1, 'e'), ''), 'organic') AS medium,
        COALESCE(NULLIF(REGEXP_SUBSTR(utm_activity.queryparameters, 'utm_campaign=([^&]+)', 1, 1, 'e'), ''), 'organic') AS campaign,
        utm_activity.activitytypeid,
        NULL AS name,
        NULL AS description,
        2 AS priority,
        0 AS utm_rank
      FROM mql_date mql
      JOIN marketo.activities mrc
        ON mql.leadid = mrc.leadid
       AND mrc.primaryattributevalue = 'MQL Most Recent Campaign'
       AND mrc.activitydate BETWEEN mql.MQL_date - INTERVAL '1 HOUR' AND mql.MQL_date + INTERVAL '1 HOUR'
      JOIN marketo.activities mtd
        ON mql.leadid = mtd.leadid
       AND mtd.primaryattributevalue = 'MQL Type Details'
       AND mtd.newvalue = mrc.newvalue
       AND mtd.activitydate BETWEEN mql.MQL_date - INTERVAL '1 HOUR' AND mql.MQL_date + INTERVAL '1 HOUR'
      JOIN marketo.activities utm_activity
        ON mql.leadid = utm_activity.leadid
       AND utm_activity.primaryattributevalue = mrc.newvalue
       AND utm_activity.queryparameters IS NOT NULL
       AND utm_activity.activitydate BETWEEN mql.MQL_date - INTERVAL '1 HOUR' AND mql.MQL_date + INTERVAL '1 HOUR'
      WHERE mql.categorized_reason = 'Email - Clicks Link in Email'
      UNION ALL
      -- Priority 2b: Fallback without UTMs – set campaign = MRC/MTD key (±1 HOUR)
      SELECT
        mql.leadid,
        COALESCE(mtd.activitydate, mrc.activitydate) AS activity_date,
        mql.MQL_date,
        mql.marketoguid,
        mql.categorized_reason,
        mql.MQL_Reason_Medium,
        mql.new_lead_score,
        mql.old_lead_score,
        mrc.primaryattributevalue,
        NULL AS link,
        NULL AS effective_link,
        CAST(REGEXP_SUBSTR(mrc.newvalue, '-(\\d{4})[\\.-]', 1, 1, 'e') AS VARCHAR) AS campaign_id_override,
        NULL AS raw_source,
        NULL AS raw_medium,
        NULL AS raw_campaign,
        'organic' AS source,
        'organic' AS medium,
        mrc.newvalue AS campaign,
        NULL AS activitytypeid,
        NULL AS name,
        NULL AS description,
        3 AS priority,
        0 AS utm_rank
      FROM mql_date mql
      JOIN marketo.activities mrc
        ON mql.leadid = mrc.leadid
       AND mrc.primaryattributevalue = 'MQL Most Recent Campaign'
       AND mrc.activitydate BETWEEN mql.MQL_date - INTERVAL '1 HOUR' AND mql.MQL_date + INTERVAL '1 HOUR'
      JOIN marketo.activities mtd
        ON mql.leadid = mtd.leadid
       AND mtd.primaryattributevalue = 'MQL Type Details'
       AND mtd.newvalue = mrc.newvalue
       AND mtd.activitydate BETWEEN mql.MQL_date - INTERVAL '1 HOUR' AND mql.MQL_date + INTERVAL '1 HOUR'
      WHERE mql.categorized_reason = 'Email - Clicks Link in Email'
    ) AS combined_clicks
  ),
  email_click AS (
    SELECT * FROM email_clicks
    WHERE row_num = 1
  ),
  cumulative_score_activities AS (
    SELECT
      mql.leadid,
      mql.MQL_date,
      mql.marketoguid,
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
         'Web - Visits Key Webpages action Change Score',
         'List Import - Content Syndication',
         'Web - Content Syndication Resource Download',
         'Content Syndication - Engagement',
         'Web - Content Syndication',
         'Email - Exclaimer Link',
         'Form - Person Created',
         'Form - New Person Created',
         'Web - Case Study',
         'Web - Case Study - PARTNER',
         'Web - Case Study - PROSPECT',
         'Web - Multiple Pages in 1 Day',
         'Web - Resource Downloaded',
         'Web - Resource Downloaded - PARTNER',
         'Web - Resource Downloaded - PROSPECT',
         'Form - Gated Download',
         'Web - Searches Marketplace',
         'Web - Searches Marketplace - PARTNER',
         'Web - Searches Marketplace - PROSPECT',
         'Web - Searches Vendors',
         'Web - Visits Key Webpages',
         'ZZ-Firmographic-MPN'
    ) AND mql.categorized_reason NOT LIKE 'Web - Resource Downloaded%' AND mql.categorized_reason NOT IN ('Web - Visits Key Webpages', 'Web - Multiple Pages in 1 Day', 'Web - Searches Vendors', 'Web - Case Study')
  ),
  resource_download_mqls AS (
    SELECT
      mql.*,
      details.form_name
    FROM mql_date mql
    JOIN (
      SELECT
        marketoguid,
        form_name,
        ROW_NUMBER() OVER(PARTITION BY marketoguid ORDER BY priority, closeness) as rn
      FROM (
        -- Priority 1: MQL Most Recent Campaign
        SELECT
          m.marketoguid,
          a.newvalue AS form_name,
          1 AS priority,
          ABS(EXTRACT(EPOCH FROM (m.MQL_date - a.activitydate))) as closeness
        FROM mql_date m
        JOIN marketo.activities a ON m.leadid = a.leadid
        WHERE m.categorized_reason LIKE 'Web - Resource Downloaded%'
          AND a.primaryattributevalue = 'MQL Most Recent Campaign'
          AND a.newvalue ~* '^[a-zA-Z]{2}-'
          AND a.activitydate BETWEEN m.MQL_date - INTERVAL '5 minutes' AND m.MQL_date + INTERVAL '5 minutes'
        UNION ALL
        -- Priority 2: MQL Type Details
        SELECT
          m.marketoguid,
          a.newvalue AS form_name,
          2 AS priority,
          ABS(EXTRACT(EPOCH FROM (m.MQL_date - a.activitydate))) as closeness
        FROM mql_date m
        JOIN marketo.activities a ON m.leadid = a.leadid
        WHERE m.categorized_reason LIKE 'Web - Resource Downloaded%'
          AND a.primaryattributevalue = 'MQL Type Details'
          AND a.newvalue ~* '^[a-zA-Z]{2}-'
          AND a.activitydate BETWEEN m.MQL_date - INTERVAL '5 minutes' AND m.MQL_date + INTERVAL '5 minutes'
      )
    ) details ON mql.marketoguid = details.marketoguid AND details.rn = 1
    WHERE mql.categorized_reason LIKE 'Web - Resource Downloaded%'
  ),
  web_visit_mqls AS (
    SELECT
      mql.*,
      details.form_name
    FROM mql_date mql
    JOIN (
      SELECT
        marketoguid,
        form_name,
        ROW_NUMBER() OVER(PARTITION BY marketoguid ORDER BY priority, closeness) as rn
      FROM (
        -- Priority 1: MQL Most Recent Campaign
        SELECT
          m.marketoguid,
          CASE
            WHEN m.categorized_reason = 'Web - Searches Vendors'
            THEN COALESCE(NULLIF(REGEXP_SUBSTR(a.newvalue, 'vendors/([^/]+)', 1, 1, 'e'), ''), 'N/A')
            WHEN m.categorized_reason = 'Web - Case Study'
            THEN COALESCE(NULLIF(REGEXP_SUBSTR(a.newvalue, 'case-study/([^/]+)', 1, 1, 'e'), ''), 'N/A')
            ELSE a.newvalue
          END AS form_name,
          1 AS priority,
          ABS(EXTRACT(EPOCH FROM (m.MQL_date - a.activitydate))) as closeness
        FROM mql_date m
        JOIN marketo.activities a ON m.leadid = a.leadid
        WHERE m.categorized_reason IN ('Web - Visits Key Webpages', 'Web - Multiple Pages in 1 Day', 'Web - Searches Vendors', 'Web - Case Study')
          AND a.primaryattributevalue = 'MQL Most Recent Campaign'
          AND (
            (m.categorized_reason IN ('Web - Visits Key Webpages', 'Web - Multiple Pages in 1 Day') AND (a.newvalue LIKE 'www.%' OR a.newvalue LIKE 'app.%')) OR
            (m.categorized_reason = 'Web - Searches Vendors' AND a.newvalue LIKE 'www.%') OR
            (m.categorized_reason = 'Web - Case Study' AND a.newvalue LIKE 'www.%')
          )
          AND a.activitydate BETWEEN m.MQL_date - INTERVAL '5 minutes' AND m.MQL_date + INTERVAL '5 minutes'
        UNION ALL
        -- Priority 2: MQL Type Details
        SELECT
          m.marketoguid,
          CASE
            WHEN m.categorized_reason = 'Web - Searches Vendors'
            THEN COALESCE(NULLIF(REGEXP_SUBSTR(a.newvalue, 'vendors/([^/]+)', 1, 1, 'e'), ''), 'N/A')
            WHEN m.categorized_reason = 'Web - Case Study'
            THEN COALESCE(NULLIF(REGEXP_SUBSTR(a.newvalue, 'case-study/([^/]+)', 1, 1, 'e'), ''), 'N/A')
            ELSE a.newvalue
          END AS form_name,
          2 AS priority,
          ABS(EXTRACT(EPOCH FROM (m.MQL_date - a.activitydate))) as closeness
        FROM mql_date m
        JOIN marketo.activities a ON m.leadid = a.leadid
        WHERE m.categorized_reason IN ('Web - Visits Key Webpages', 'Web - Multiple Pages in 1 Day', 'Web - Searches Vendors', 'Web - Case Study')
          AND a.primaryattributevalue = 'MQL Type Details'
          AND (
            (m.categorized_reason IN ('Web - Visits Key Webpages', 'Web - Multiple Pages in 1 Day') AND (a.newvalue LIKE 'www.%' OR a.newvalue LIKE 'app.%')) OR
            (m.categorized_reason = 'Web - Searches Vendors' AND a.newvalue LIKE 'www.%') OR
            (m.categorized_reason = 'Web - Case Study' AND a.newvalue LIKE 'www.%')
          )
          AND a.activitydate BETWEEN m.MQL_date - INTERVAL '5 minutes' AND m.MQL_date + INTERVAL '5 minutes'
      )
    ) details ON mql.marketoguid = details.marketoguid AND details.rn = 1
    WHERE mql.categorized_reason IN ('Web - Visits Key Webpages', 'Web - Multiple Pages in 1 Day', 'Web - Searches Vendors', 'Web - Case Study')
  ),
   beyond_mql AS (
   SELECT
     mql.leadid,
     mql.MQL_date,
     mql.marketoguid,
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
       -- CORRECTED LOGIC: Use LIKE to handle whitespace differences
       WHEN mql.categorized_reason LIKE 'Prospect Lifecycle.03.1 - 2025 Beyond Flagship MQL%action Change Score'
       THEN 'EV-2025-06-Beyond-Flagship-NA-2500'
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
       -- CORRECTED LOGIC: Use LIKE to handle whitespace differences
       WHEN mql.categorized_reason LIKE 'Prospect Lifecycle.03.1 - 2025 Beyond Flagship MQL%action Change Score'
       THEN DATE '2025-06-11'
       ELSE NULL::TIMESTAMP
     END AS attended_event_date,
     'Beyond' AS Interest_Category,
     NULL AS iCap_Event_Attended,
     NULL AS iCap_Interest,
     'Beyond' AS MQL_type,
     NULL AS Interest_Category_Flag,
     NULL AS Attended_Event_Name_Existing,
     NULL::TIMESTAMP AS attended_event_date_Existing,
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
   -- CORRECTED LOGIC: Use LIKE to handle whitespace differences
   OR mql.categorized_reason LIKE 'Prospect Lifecycle.03.1 - 2025 Beyond Flagship MQL%action Change Score'
),
   custom_vendor_mqls AS (
    SELECT
      mql.leadid,
      mql.MQL_date,
      mql.marketoguid,
      mql.categorized_reason,
      mql.MQL_Reason_Medium,
      mql.new_lead_score,
      mql.old_lead_score,
        'Program Enrollment' AS Interest_Category,
      NULL AS MQL_type,
      NULL AS iCap_Event_Attended,
      NULL AS iCap_Interest,
      NULL AS Attended_Event_Name,
      NULL::TIMESTAMP AS attended_event_date,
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
program_enrollment_mqls AS (
    WITH program_enrollment_mql_triggers AS (
        -- Find the MQLs triggered by the new 'MQL Type' data value change.
        SELECT
            a.leadid, a.activitydate AS mql_date, a.marketoguid, a.reason
        FROM marketo.activities a
        JOIN filtered_leads l ON a.leadid = l.id
        WHERE a.activitytypeid = '13' AND a.primaryattributevalue = 'MQL Type'
          AND a.newvalue = 'Program Enrollment' AND a.activitydate >= '2025-08-04'
    ),
    program_enrollment_mql_details AS (
        -- Find the associated 'MQL Type Details' activity that contains the form name.
        SELECT
            mql.leadid, mql.mql_date, mql.marketoguid, mql.reason, det.newvalue AS form_name,
            ROW_NUMBER() OVER(PARTITION BY mql.marketoguid ORDER BY ABS(EXTRACT(EPOCH FROM (mql.mql_date - det.activitydate)))) as rn_detail
        FROM program_enrollment_mql_triggers mql
        JOIN marketo.activities det ON mql.leadid = det.leadid
        WHERE det.primaryattributevalue = 'MQL Type Details'
          AND det.newvalue LIKE 'WC-%'
          AND det.activitydate::date = mql.mql_date::date
    )
    SELECT
        d.leadid, d.mql_date, d.marketoguid, d.reason AS categorized_reason, 'Program Enrollment' AS MQL_Reason_Medium,
        NULL::INTEGER AS new_lead_score, NULL::INTEGER AS old_lead_score, NULL AS iCap_Event_Attended, NULL AS iCap_Interest,
        'Program Enrollment' AS interest_category, 'Program Enrollment' AS mql_type, NULL AS Attended_Event_Name,
        NULL::TIMESTAMP AS attended_event_date, d.form_name, NULL AS source, NULL AS medium, d.form_name AS campaign,
        CAST(REGEXP_SUBSTR(d.form_name, '-(\\d{4})\\.', 1, 1, 'e') AS VARCHAR) AS campaign_id,
        NULL AS raw_source, NULL AS raw_medium, NULL AS raw_campaign, 'Program Enrollment' AS source_type
    FROM program_enrollment_mql_details d
    WHERE d.rn_detail = 1
   ),
  registered_events AS (
    SELECT
      *,
      ROW_NUMBER() OVER (PARTITION BY marketoguid ORDER BY priority, closeness) AS rn
    FROM (
      -- New logic: Prioritize the LATEST 'MQL Type Details' within 1 hour for MQLs on/after 2025-08-05
      SELECT
          leadid,
          marketoguid,
          MQL_date,
          event_registered,
          event_registered_date,
          source,
          medium,
          campaign,
          campaign_id,
          1 AS priority, -- This new logic gets top priority
          closeness
      FROM (
     SELECT
         mql.leadid,
              mql.marketoguid,
              mql.MQL_date,
              a.newvalue AS event_registered,
              a.activitydate AS event_registered_date,
              NULL AS source,
              NULL AS medium,
              NULL AS campaign,
              NULL AS campaign_id,
              ABS(EXTRACT(EPOCH FROM (mql.MQL_date - a.activitydate))) as closeness,
              -- Rank activities to find the latest one if multiple exist in the window
              ROW_NUMBER() OVER(PARTITION BY mql.marketoguid ORDER BY a.activitydate DESC) as rn_activity
          FROM mql_date mql
          JOIN marketo.activities a ON mql.leadid = a.leadid
          WHERE mql.MQL_date >= '2025-08-05'
            AND mql.categorized_reason IN ('Event - Pax8 Event Registered action Change Score', 'Event - Registration action Change Score','Channel Event Registered')
            AND a.primaryattributevalue = 'MQL Type Details'
            AND a.newvalue LIKE 'EV-%' -- Ensure it is a valid event name
            AND a.activitydate::date = mql.MQL_date::date
      ) sub_new
      WHERE rn_activity = 1
      UNION ALL
      -- Existing logic: Fallback for older MQLs or if the new logic finds no match
      SELECT
          mql.leadid,
          mql.marketoguid,
         mql.MQL_date,
         CASE
              WHEN a.activitytypeid = '46' AND a.description LIKE 'Clicked%' THEN a.description
              WHEN a.activitytypeid = '46' AND a.description LIKE 'Registered%' THEN TRIM(SUBSTRING(a.description FROM POSITION(':' IN a.description) + 1))
              WHEN a.activitytypeid = '44' THEN a.primaryattributevalue
              WHEN a.activitytypeid = '42' THEN a.primaryattributevalue
         END AS event_registered,
         a.activitydate AS event_registered_date,
         CASE
              WHEN a.activitytypeid = '46' AND a.description LIKE 'Clicked%' THEN COALESCE(NULLIF(REGEXP_SUBSTR(a.description, 'utm_source=([^&]+)', 1, 1, 'e'), ''), 'organic')
             ELSE NULL
         END AS source,
         CASE
              WHEN a.activitytypeid = '46' AND a.description LIKE 'Clicked%' THEN COALESCE(NULLIF(REGEXP_SUBSTR(a.description, 'utm_medium=([^&]+)', 1, 1, 'e'), ''), 'organic')
             ELSE NULL
         END AS medium,
         CASE
              WHEN a.activitytypeid = '46' AND a.description LIKE 'Clicked%' THEN COALESCE(NULLIF(REGEXP_SUBSTR(a.description, 'utm_campaign=([^&]+)', 1, 1, 'e'), ''), 'organic')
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
                     THEN CAST(SUBSTRING(REGEXP_SUBSTR(a.description, 'utm_campaign=([^&]+)', 1, 1, 'e'), 1, 4) AS VARCHAR)
                     ELSE REGEXP_SUBSTR(a.description, 'utm_campaign=([^&]+)', 1, 1, 'e')
                 END
             ELSE NULL
         END AS campaign_id,
          2 AS priority, -- This existing logic is the fallback
          ABS(EXTRACT(EPOCH FROM (mql.MQL_date - a.activitydate))) as closeness
     FROM mql_date mql
      JOIN marketo.activities a ON mql.leadid = a.leadid
      WHERE mql.categorized_reason IN ('Event - Pax8 Event Registered action Change Score', 'Event - Registration action Change Score')
        AND (
          (a.activitytypeid = '46' AND a.activitydate <= mql.MQL_date AND (a.description LIKE 'Clicked%' OR a.description LIKE 'Registered%')) OR
          (a.activitytypeid = '44' AND a.activitydate BETWEEN mql.MQL_date - INTERVAL '2 HOURS' AND mql.MQL_date + INTERVAL '2 HOURS' AND a.attributes LIKE '%"New Status":"Registered"%') OR
          (a.activitytypeid = '42' AND a.activitydate BETWEEN mql.MQL_date - INTERVAL '2 HOURS' AND mql.MQL_date + INTERVAL '2 HOURS' AND a.attributes LIKE '%Registered%')
        )
    ) AS sub
  ),
-- New CTE for Guided Growth MQLs, which have a separate logic path.
guided_growth_mqls AS (
    WITH guided_growth_mql_triggers AS (
        -- First, find the specific data value change that defines this MQL type.
        SELECT
            a.leadid,
            a.activitydate AS mql_date,
            a.marketoguid,
            a.reason
        FROM marketo.activities a
        JOIN filtered_leads l ON a.leadid = l.id
        WHERE a.activitytypeid = '13' -- Data Value Changed
          AND a.primaryattributevalue = 'MQL Type'
          AND a.newvalue = 'Guided growth'
          AND a.activitydate >= '2025-08-04'
    ),
    mql_details AS (
        -- Next, find the associated 'MQL Type Details' activity that happened on the same day.
        SELECT
            mql.leadid,
            mql.mql_date,
            mql.marketoguid,
            mql.reason,
            det.newvalue AS form_name,
            -- Rank the details to find the one closest in time to the MQL trigger.
            ROW_NUMBER() OVER(PARTITION BY mql.marketoguid ORDER BY ABS(EXTRACT(EPOCH FROM (mql.mql_date - det.activitydate)))) as rn_detail
        FROM guided_growth_mql_triggers mql
        JOIN marketo.activities det ON mql.leadid = det.leadid
        WHERE det.primaryattributevalue = 'MQL Type Details'
          AND det.newvalue LIKE 'GG-%'
          AND det.activitydate::date = mql.mql_date::date
    )
    -- Select the final fields, ensuring the column structure matches for the UNION.
    SELECT
        d.leadid,
        d.mql_date,
        d.marketoguid,
        d.reason AS categorized_reason,
        'Guided Growth' AS MQL_Reason_Medium,
        NULL::INTEGER AS new_lead_score,
        NULL::INTEGER AS old_lead_score,
        NULL AS iCap_Event_Attended,
        NULL AS iCap_Interest,
        'Guided Growth' AS interest_category,
        'Guided Growth' AS mql_type,
        NULL AS Attended_Event_Name,
        NULL::TIMESTAMP AS attended_event_date,
        d.form_name,
        NULL AS source,
        NULL AS medium,
        d.form_name AS campaign,
        CAST(REGEXP_SUBSTR(d.form_name, '-(\\d{4})$', 1, 1, 'e') AS VARCHAR) AS campaign_id,
        NULL AS raw_source,
        NULL AS raw_medium,
        NULL AS raw_campaign,
        'Guided Growth' AS source_type
    FROM mql_details d
    WHERE d.rn_detail = 1
),
   combined_results AS (
SELECT
    mql.leadid,
    mql.MQL_date,
    mql.marketoguid,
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
    NULL::TIMESTAMP AS attended_event_date,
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
   LEFT JOIN booth_visits bv ON mql.marketoguid = bv.marketoguid AND bv.rn = 1
   LEFT JOIN icap_interests ic ON mql.marketoguid = ic.marketoguid AND ic.rn = 1
   WHERE mql.categorized_reason = 'Event - Industry Event Hot Lead action Change Score'
  UNION ALL
  SELECT
    mql.leadid,
    mql.MQL_date,
    mql.marketoguid,
    mql.categorized_reason,
    mql.MQL_Reason_Medium,
    mql.new_lead_score,
    mql.old_lead_score,
    NULL AS iCap_Event_Attended,
    NULL AS iCap_Interest,
    'Pax8 Event' AS interest_category,
    CASE
      WHEN ae.attended_event_date IS NOT NULL
           AND ABS(EXTRACT(EPOCH FROM (mql.MQL_date - ae.attended_event_date)))/86400 <= 2
           AND AE.Attended_Event_Name IN ('EV-2024-10-Beyond-EMEA-1863','EV-2024-06-Beyond-NA-1116','EV-2025-10-Beyond-EMEA-2576','EV-2025-06-Beyond-Flagship-NA-2500','EV-2025-06-Beyond-NA-2208')
      THEN 'Beyond'
      ELSE 'Pax8 Event'
    END AS mql_type,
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
      ELSE NULL::TIMESTAMP
    END AS attended_event_date,
    NULL AS form_name,
    NULL AS source,
    NULL AS medium,
    NULL AS campaign,
    NULL AS campaign_id,
    NULL AS raw_source,
    NULL AS raw_medium,
    NULL AS raw_campaign,
    'Pax8 Attended' AS source_type
  FROM mql_date mql
  LEFT JOIN attended_events ae ON mql.marketoguid = ae.marketoguid AND ae.rn = 1
  WHERE mql.categorized_reason IN ('Event - Pax8 Event Attended action Change Score')
  UNION ALL
  -- New union for Industry Event Attended categorized reasons
  SELECT
    mql.leadid,
    mql.MQL_date,
    mql.marketoguid,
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
      ELSE NULL::TIMESTAMP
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
  LEFT JOIN attended_events ae ON mql.marketoguid = ae.marketoguid AND ae.rn = 1
  WHERE mql.categorized_reason IN ('Event - Industry Event Attended action Change Score')
  UNION ALL
  SELECT
    ff.leadid,
    ff.MQL_date,
    ff.marketoguid,
    ff.categorized_reason,
    ff.MQL_Reason_Medium,
    ff.new_lead_score,
    ff.old_lead_score,
    NULL AS iCap_Event_Attended,
    NULL AS iCap_Interest,
    'Contact Request' AS interest_category,
    'Contact Request' AS mql_type,
    NULL AS Attended_Event_Name,
    NULL::TIMESTAMP AS attended_event_date,
    ff.form_name,
    ff.source,
    ff.medium,
    ff.campaign,
    CASE
      WHEN ff.campaign LIKE '2022%' OR ff.campaign LIKE '2023%' OR ff.campaign LIKE '2024%' THEN ff.campaign
      WHEN ff.campaign ~ '^[0-9]' THEN CAST(SUBSTRING(ff.campaign, 1, 4) AS VARCHAR)
      ELSE ff.campaign
    END AS campaign_id,
    ff.raw_source,
    ff.raw_medium,
    ff.raw_campaign,
    'Form Fill' AS source_type
  FROM form_fill ff
  UNION ALL
  SELECT
    cv.leadid,
    cv.MQL_date,
    cv.marketoguid,
    cv.categorized_reason,
    cv.MQL_Reason_Medium,
    cv.new_lead_score,
    cv.old_lead_score,
    NULL AS iCap_Event_Attended,
    NULL AS iCap_Interest,
    'Accumulated Activity' AS interest_category,
    'Accumulated Activity' AS mql_type,
    NULL AS Attended_Event_Name,
    NULL::TIMESTAMP AS attended_event_date,
    NULL AS form_name,
    cv.source,
    cv.medium,
    cv.campaign,
    CASE
      WHEN cv.campaign LIKE '2022%' OR cv.campaign LIKE '2023%' OR cv.campaign LIKE '2024%' THEN cv.campaign
      WHEN cv.campaign ~ '^[0-9]' THEN CAST(SUBSTRING(cv.campaign, 1, 4) AS VARCHAR)
      ELSE cv.campaign
    END AS campaign_id,
    cv.raw_source,
    cv.raw_medium,
    cv.raw_campaign,
    'Cumulative Score - Web' AS source_type
  FROM campaign_visits cv
  UNION ALL
  SELECT
    ec.leadid,
    ec.MQL_date,
    ec.marketoguid,
    ec.categorized_reason,
    ec.MQL_Reason_Medium,
    ec.new_lead_score,
    ec.old_lead_score,
    NULL AS iCap_Event_Attended,
    NULL AS iCap_Interest,
    'Accumulated Activity' AS interest_category,
    'Accumulated Activity' AS mql_type,
    NULL AS Attended_Event_Name,
    NULL::TIMESTAMP AS attended_event_date,
    NULL AS form_name,
    ec.source,
    ec.medium,
    ec.campaign,
    COALESCE(
        CAST(ec.campaign_id_override AS VARCHAR),
    CASE
      WHEN ec.campaign LIKE '2022%' OR ec.campaign LIKE '2023%' OR ec.campaign LIKE '2024%' THEN ec.campaign
      WHEN ec.campaign ~ '^[0-9]' THEN CAST(SUBSTRING(ec.campaign, 1, 4) AS VARCHAR)
      ELSE ec.campaign
        END
    ) AS campaign_id,
    ec.raw_source,
    ec.raw_medium,
    ec.raw_campaign,
    'Cumulative Score - Email' AS source_type
  FROM email_click ec
  UNION ALL
  SELECT
    ia.leadid,
    ia.MQL_date,
    ia.marketoguid,
    ia.categorized_reason,
    ia.MQL_Reason_Medium,
    ia.new_lead_score,
    ia.old_lead_score,
    NULL AS iCap_Event_Attended,
    NULL AS iCap_Interest,
    'Accumulated Activity' AS interest_category,
    'Accumulated Activity' AS mql_type,
    NULL AS Attended_Event_Name,
    NULL::TIMESTAMP AS attended_event_date,
    NULL AS form_name,
    NULL AS source,
    NULL AS medium,
    NULL AS campaign,
    NULL AS campaign_id,
    NULL AS raw_source,
    NULL AS raw_medium,
    NULL AS raw_campaign,
    'Cumulative Score - Others' AS source_type
  FROM cumulative_score_activities ia
  UNION ALL
  SELECT
    bm.leadid,
    bm.MQL_date,
    bm.marketoguid,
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
    um.marketoguid,
    um.categorized_reason,
    um.MQL_Reason_Medium,
    um.new_lead_score,
    um.old_lead_score,
    NULL AS iCap_Event_Attended,
    NULL AS iCap_Interest,
    um.Interest_Category,
    'Program Enrollment' AS mql_type,
    NULL AS Attended_Event_Name,
    NULL::TIMESTAMP AS attended_event_date,
    NULL AS form_name,
    NULL AS source,
    NULL AS medium,
    NULL AS campaign,
    NULL AS campaign_id,
    NULL AS raw_source,
    NULL AS raw_medium,
    NULL AS raw_campaign,
    'Program Enrollment' AS source_type
  FROM custom_vendor_mqls um
  UNION ALL
  SELECT
    um.leadid,
    um.MQL_date,
    um.marketoguid,
    'Merged Lead' AS categorized_reason,
    'Merged Lead' AS MQL_Reason_Medium,
    um.new_lead_score,
    um.old_lead_score,
    NULL AS iCap_Event_Attended,
    NULL AS iCap_Interest,
    'Undefined' AS interest_category,
    'Undefined' AS mql_type,
    NULL AS Attended_Event_Name,
    NULL::TIMESTAMP AS attended_event_date,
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
    mql.marketoguid,
    mql.categorized_reason,
    'Partner Signup' AS MQL_Reason_Medium,
    mql.new_lead_score,
    mql.old_lead_score,
    NULL AS iCap_Event_Attended,
    NULL AS iCap_Interest,
    'Partner Signup' AS interest_category,
    'Partner Signup' AS mql_type,
    NULL AS Attended_Event_Name,
    NULL::TIMESTAMP AS attended_event_date,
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
    mql.marketoguid,
    'Web - Clicks from Campaigns action Change Score-PC-2024-Prospect WarmUp Campaign Parent-NA-2124' AS categorized_reason,
    'Web' AS MQL_Reason_Medium,
    mql.new_lead_score,
    mql.old_lead_score,
    NULL AS iCap_Event_Attended,
    NULL AS iCap_Interest,
    'Accumulated Activity' AS interest_category,
    'Accumulated Activity' AS mql_type,
    NULL AS Attended_Event_Name,
    NULL::TIMESTAMP AS attended_event_date,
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
  SELECT
    mql.leadid,
    mql.MQL_date,
    mql.marketoguid,
    mql.categorized_reason,
    mql.MQL_Reason_Medium,
    mql.new_lead_score,
    mql.old_lead_score,
    NULL AS iCap_Event_Attended,
    NULL AS iCap_Interest,
    CASE
      WHEN re.event_registered_date IS NOT NULL
           AND ABS(EXTRACT(EPOCH FROM (mql.MQL_date - re.event_registered_date)))/86400 <= 2
           AND re.event_registered ILIKE '%Beyond%'
      THEN 'Beyond'
      ELSE 'Pax8 Event'
    END AS interest_category,
    CASE
      WHEN re.event_registered_date IS NOT NULL
           AND ABS(EXTRACT(EPOCH FROM (mql.MQL_date - re.event_registered_date)))/86400 <= 2
           AND re.event_registered ILIKE '%Beyond%'
      THEN 'Beyond'
      ELSE 'Pax8 Event'
    END AS mql_type,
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
      ELSE NULL::TIMESTAMP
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
    ON mql.marketoguid = re.marketoguid AND re.rn = 1
  WHERE mql.categorized_reason IN ('Event - Pax8 Event Registered action Change Score', 'Event - Registration action Change Score','Channel Event Registered')
  UNION ALL
  -- Add the new Guided Growth MQLs to the combined set.
  SELECT
    gg.leadid,
    gg.mql_date,
    gg.marketoguid,
    gg.categorized_reason,
    gg.MQL_Reason_Medium,
    gg.new_lead_score,
    gg.old_lead_score,
    gg.iCap_Event_Attended,
    gg.iCap_Interest,
    gg.interest_category,
    gg.mql_type,
    gg.Attended_Event_Name,
    gg.attended_event_date,
    gg.form_name,
    gg.source,
    gg.medium,
    gg.campaign,
    gg.campaign_id,
    gg.raw_source,
    gg.raw_medium,
    gg.raw_campaign,
    gg.source_type
  FROM guided_growth_mqls gg
  UNION ALL
  -- Add the new Program Enrollment MQLs to the combined set.
  SELECT
    pe.leadid, pe.mql_date, pe.marketoguid, pe.categorized_reason, pe.MQL_Reason_Medium,
    pe.new_lead_score, pe.old_lead_score, pe.iCap_Event_Attended, pe.iCap_Interest,
    pe.interest_category, pe.mql_type, pe.Attended_Event_Name, pe.attended_event_date,
    pe.form_name, pe.source, pe.medium, pe.campaign, pe.campaign_id, pe.raw_source,
    pe.raw_medium, pe.raw_campaign, pe.source_type
  FROM program_enrollment_mqls pe
  UNION ALL
  -- Add the new Resource Download MQLs to the combined set.
  SELECT
    rd.leadid,
    rd.MQL_date,
    rd.marketoguid,
    rd.categorized_reason,
    rd.MQL_Reason_Medium,
    rd.new_lead_score,
    rd.old_lead_score,
    NULL AS iCap_Event_Attended,
    NULL AS iCap_Interest,
    'Accumulated Activity' AS interest_category,
    'Accumulated Activity' AS mql_type,
    NULL AS Attended_Event_Name,
    NULL::TIMESTAMP AS attended_event_date,
    rd.form_name,
    NULL AS source,
    NULL AS medium,
    NULL AS campaign,
    NULL AS campaign_id,
    NULL AS raw_source,
    NULL AS raw_medium,
    NULL AS raw_campaign,
    'Resource Download' AS source_type
  FROM resource_download_mqls rd
  UNION ALL
  -- Add the new Web Visit MQLs to the combined set.
  SELECT
    wv.leadid,
    wv.MQL_date,
    wv.marketoguid,
    wv.categorized_reason,
    wv.MQL_Reason_Medium,
    wv.new_lead_score,
    wv.old_lead_score,
    NULL AS iCap_Event_Attended,
    NULL AS iCap_Interest,
    'Accumulated Activity' AS interest_category,
    'Accumulated Activity' AS mql_type,
    NULL AS Attended_Event_Name,
    NULL::TIMESTAMP AS attended_event_date,
    wv.form_name,
    NULL AS source,
    NULL AS medium,
    NULL AS campaign,
    NULL AS campaign_id,
    NULL AS raw_source,
    NULL AS raw_medium,
    NULL AS raw_campaign,
    'Web Visit' AS source_type
  FROM web_visit_mqls wv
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
),
-- Optimization 3: Simplify the dim_partner logic to prevent duplicate rows.
-- This version gets only the current partner information, which avoids the need for a final DISTINCT.
dim_partner AS (
    SELECT
        dpa.partner_attr_value AS salesforce_account_id,
        cp.partner_key as current_partner_key
    FROM dwh.dim_partner cp
    LEFT JOIN dwh.dim_partner_attribute dpa
        ON cp.partner_uuid = dpa.partner_uuid
        AND dpa.partner_attr_name = 'salesforce_account_id'
        AND dpa.is_latest = TRUE
    WHERE cp.is_current = TRUE
    AND cp.partner_is_deleted IS NOT TRUE
    AND cp.partner_is_test IS NOT TRUE
)
-- Final Select: The DISTINCT has been removed.
SELECT
   cs.leadid,
   cs.MQL_date::date,
   cs.marketoguid as mql_date_marketoguid,
   REPLACE(
       REPLACE(cs.categorized_reason,
       'Event - Pax8 Event Registered action Change Score', 'Channel Event Registered'),
       'Event - Industry Event Attended action Change Score', 'Industry Event Attended'
   ) AS categorized_reason,
   REPLACE(cs.mql_type, 'Pax8 Event', 'Channel Event') AS mql_type,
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
CASE
  -- 1) Events: last 4 of attended name
  WHEN cs.Attended_Event_Name IS NOT NULL THEN RIGHT(cs.Attended_Event_Name, 4)
  -- 2) Email/web organic: extract the 4 digits before . or end (e.g., -3850.EM-01 → 3850)
  WHEN cs.source = 'organic' THEN
      COALESCE(
        REGEXP_SUBSTR(cs.campaign, '-(\\d{4})\\.', 1, 1, 'e'),
        REGEXP_SUBSTR(cs.campaign, '-(\\d{4})$', 1, 1, 'e'),
        REGEXP_SUBSTR(cs.campaign, '-(\\d{4})-', 1, 1, 'e'),
        -- If campaign id pattern not found and campaign is null, fallback to campaign_name (from dc)
        CASE WHEN cs.campaign IS NULL THEN dc.campaign_name ELSE NULL END
      )
  -- 3) Already numeric 4-digit ids (but not the year)
  WHEN cs.campaign_id ~ '^[0-9]{4}'
       AND cs.campaign_id NOT LIKE '2022%'
       AND cs.campaign_id NOT LIKE '2023%'
       AND cs.campaign_id NOT LIKE '2024%' THEN cs.campaign_id
  -- 4) No id found
  WHEN cs.campaign_id IS NULL THEN NULL
  ELSE '0000'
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
   l.sfdcaccountid,
   dp.current_partner_key
FROM combined_results cs
LEFT JOIN mart_marketing.dim_campaign dc
   ON dc.campaign_id = cs.campaign_id
   AND dc.is_current = true
   AND dc.campaign_source_system = 'Marketo'
-- This join is now just for enrichment, not filtering.
LEFT JOIN filtered_leads l
   ON l.id = cs.leadid
LEFT JOIN ProspectSignedDates psd
   ON psd.leadid = cs.leadid
-- The join to the simplified dim_partner should no longer create duplicates.
LEFT JOIN dim_partner dp ON dp.salesforce_account_id = l.sfdcaccountid
-- The WHERE clause that used to be here has been moved to the `filtered_leads` CTE.
--where cs.leadid = '5401407'
--where cs.mql_type = 'Accumulated Activity'
--where attended_event_name ilike '%Beyond%'
--and cs.leadid = '2209969'
-- Where categorized_reason = 'Web - Resource Downloaded'
order by mql_date desc
)

-- Final SELECT statement to get MQL totals by mql_type, country, partner_segmentation for each month
-- Filtered to US/CA countries and A1-A4, A6 partner segmentations
SELECT 
    m.mql_type,
    r.country,
    r.partner_segmentation,
    DATE_TRUNC('month', m.MQL_date) as month,
    COUNT(*) as total_mqls
FROM mqls m
LEFT JOIN records r ON m.leadid = r.leadid
WHERE r.country IN ('US', 'CA')
  AND r.partner_segmentation IN ('A1', 'A2', 'A3', 'A4', 'A6')
  AND m.MQL_date >= '2025-07-01'
  AND m.MQL_date < '2025-10-01'
GROUP BY 
    m.mql_type,
    r.country,
    r.partner_segmentation,
    DATE_TRUNC('month', m.MQL_date)
ORDER BY 
    month DESC,
    m.mql_type,
    r.country,
    r.partner_segmentation,
    total_mqls DESC