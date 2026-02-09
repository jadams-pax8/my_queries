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
  )
  -- 3. Build the main MQL set (no ORDER BY needed here)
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
    WHERE CAST(activitydate AS DATE) BETWEEN '2025-04-01' AND '2025-04-30'
    ORDER BY marketoguid DESC
    LIMIT 1000