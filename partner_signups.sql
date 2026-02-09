-- ============================================================================
-- Partner Signup Program Query - IMPROVED VERSION
-- ============================================================================
-- Based on Marketo Export Analysis:
--   - Form1 completion is tracked as "Add to List" activity (NOT "Fill Out Form")
--   - Form2 completion is tracked as "Fill Out Form" activity
--   - This fix addresses the issue where Form1 dates were missing
--
-- Key Changes:
--   1. Form1 now uses pattern matching for "Add to List" activities
--   2. Form2 continues to use "Fill Out Form" activities
--   3. Time calculation uses HOURS and MINUTES for better granularity (most completions happen same day)
--   4. Days calculation included as derived column (hours/24) for backward compatibility
-- ============================================================================

WITH
  ranked_members AS (
    SELECT
      pm.program,
      pm.reachedsuccessdate,
      pm.membershipdate,
      pm.statusname,
      pm.leadid,
      ROW_NUMBER() OVER (
        PARTITION BY
          pm.leadid,
          pm.statusname
        ORDER BY
          pm.membershipdate ASC,
          pm.reachedsuccessdate ASC
      ) AS row_num
    FROM
      marketo.program_members pm
    WHERE
      pm.program = 'PS-2025-Partner Signup-GLBL-3294'
      -- TESTING: Uncomment to test on a specific leadid
      -- AND pm.leadid = 5567470
  ),

  approved_signups AS (
    SELECT
      program,
      reachedsuccessdate,
      membershipdate,
      statusname,
      leadid,
      ROW_NUMBER() OVER (
        PARTITION BY leadid
        ORDER BY membershipdate ASC, reachedsuccessdate ASC
      ) AS status_sequence
    FROM
      ranked_members
    WHERE
      row_num = 1
  ),

  status_transitions AS (
    SELECT
      program,
      leadid,
      statusname,
      membershipdate,
      reachedsuccessdate,
      status_sequence,
      DATEDIFF(day, LAG(membershipdate) OVER (
        PARTITION BY leadid
        ORDER BY membershipdate ASC, reachedsuccessdate ASC
      ), membershipdate) AS days_from_previous_status,
      LAG(statusname) OVER (
        PARTITION BY leadid
        ORDER BY membershipdate ASC, reachedsuccessdate ASC
      ) AS previous_statusname
    FROM
      approved_signups
  ),

  -- IMPROVED: Form1 activity - Now using "Add to List" pattern matching
  -- Form1 completion is tracked as "Add to List" with list name containing "Filled out 1st half partner signup form"
  form1_activity AS (
    SELECT
      leadid,
      activitydate AS form1_date,
      primaryattributevalue,
      primaryattributevalueid,
      actionresult,
      activitytypeid,
      formfields,
      queryparameters,
      referrerurl,
      webpageid,
      ROW_NUMBER() OVER (
        PARTITION BY leadid
        ORDER BY activitydate ASC  -- Get first Form1 completion
      ) AS rn
    FROM
      marketo.activities
    WHERE
      -- Look for "Add to List" activities with the specific list name
      -- This is how Form1 completion is actually tracked in Marketo
      primaryattributevalue LIKE '%Filled out 1st half partner signup form%'
      -- Alternative: Use exact match if you know the exact value
      -- primaryattributevalue = 'PS-2025-Partner Signup-GLBL-3294.XL-01 Filled out 1st half partner signup form'
      AND actionresult = 'succeeded'
      -- TESTING: Uncomment to test on a specific leadid
      -- AND leadid = 5567470
  ),

  -- Form2 activity (unchanged - this was working correctly)
  form2_activity AS (
    SELECT
      leadid,
      activitydate AS form2_date,
      primaryattributevalue,
      primaryattributevalueid,
      actionresult,
      activitytypeid,
      formfields,
      queryparameters,
      referrerurl,
      webpageid,
      ROW_NUMBER() OVER (
        PARTITION BY leadid
        ORDER BY activitydate ASC  -- Get first Form2 completion
      ) AS rn
    FROM
      marketo.activities
    WHERE
      activitytypeid = 2
      AND primaryattributevalue = 'Partner Signup-Form2-1287'
      AND actionresult = 'succeeded'
      -- TESTING: Uncomment to test on a specific leadid
      -- AND leadid = 5567470
  ),

  -- Combine form activities and calculate time between forms
  form_completion_timing AS (
    SELECT
      COALESCE(f1.leadid, f2.leadid) AS leadid,
      f1.form1_date,
      f2.form2_date,
      -- Calculate hours from Form 1 to Form 2 completion (more granular than days)
      CASE
        WHEN f1.form1_date IS NOT NULL AND f2.form2_date IS NOT NULL
        THEN DATEDIFF(hour, f1.form1_date, f2.form2_date)
        ELSE NULL
      END AS hours_from_form1_to_form2,
      -- Also calculate minutes for very quick completions (optional - can remove if not needed)
      CASE
        WHEN f1.form1_date IS NOT NULL AND f2.form2_date IS NOT NULL
        THEN DATEDIFF(minute, f1.form1_date, f2.form2_date)
        ELSE NULL
      END AS minutes_from_form1_to_form2,
      -- Use Form 2 details as primary (most recent form)
      -- Fall back to Form 1 if Form 2 doesn't exist
      COALESCE(f2.primaryattributevalue, f1.primaryattributevalue) AS primaryattributevalue,
      COALESCE(f2.primaryattributevalueid, f1.primaryattributevalueid) AS primaryattributevalueid,
      COALESCE(f2.actionresult, f1.actionresult) AS actionresult,
      COALESCE(f2.activitytypeid, f1.activitytypeid) AS activitytypeid,
      COALESCE(f2.formfields, f1.formfields) AS formfields,
      COALESCE(f2.queryparameters, f1.queryparameters) AS queryparameters,
      COALESCE(f2.referrerurl, f1.referrerurl) AS referrerurl,
      COALESCE(f2.webpageid, f1.webpageid) AS webpageid
    FROM
      form1_activity f1
      FULL OUTER JOIN form2_activity f2 ON f1.leadid = f2.leadid
    WHERE
      (f1.rn = 1 OR f1.rn IS NULL)
      AND (f2.rn = 1 OR f2.rn IS NULL)
  ),

  signup_activities AS (
    SELECT
      leadid,
      primaryattributevalue,
      primaryattributevalueid,
      actionresult,
      form1_date,
      form2_date,
      hours_from_form1_to_form2,
      minutes_from_form1_to_form2,
      COALESCE(form2_date, form1_date) AS activitydate,
      activitytypeid,
      formfields,
      queryparameters,
      referrerurl,
      webpageid,
      -- Forms completion status indicator
      CASE
        WHEN form1_date IS NOT NULL AND form2_date IS NOT NULL THEN 'Both Forms'
        WHEN form1_date IS NOT NULL THEN 'Form1 Only'
        WHEN form2_date IS NOT NULL THEN 'Form2 Only'
        ELSE 'No Forms'
      END AS forms_completion_status,
      -- Extract query parameters (same as before)
      CASE
        WHEN POSITION('lang=' IN queryparameters) > 0 THEN SUBSTRING(
          queryparameters,
          POSITION('lang=' IN queryparameters) + 5,
          CASE
            WHEN POSITION(
              '&' IN SUBSTRING(
                queryparameters,
                POSITION('lang=' IN queryparameters) + 5
              )
            ) > 0 THEN POSITION(
              '&' IN SUBSTRING(
                queryparameters,
                POSITION('lang=' IN queryparameters) + 5
              )
            ) - 1
            ELSE LENGTH(queryparameters) - POSITION('lang=' IN queryparameters) - 4
          END
        )
        ELSE NULL
      END AS lang,
      CASE
        WHEN POSITION('utm_source=' IN queryparameters) > 0 THEN SUBSTRING(
          queryparameters,
          POSITION('utm_source=' IN queryparameters) + 11,
          CASE
            WHEN POSITION(
              '&' IN SUBSTRING(
                queryparameters,
                POSITION('utm_source=' IN queryparameters) + 11
              )
            ) > 0 THEN POSITION(
              '&' IN SUBSTRING(
                queryparameters,
                POSITION('utm_source=' IN queryparameters) + 11
              )
            ) - 1
            ELSE LENGTH(queryparameters) - POSITION('utm_source=' IN queryparameters) - 10
          END
        )
        ELSE NULL
      END AS utm_source,
      CASE
        WHEN POSITION('utm_medium=' IN queryparameters) > 0 THEN SUBSTRING(
          queryparameters,
          POSITION('utm_medium=' IN queryparameters) + 11,
          CASE
            WHEN POSITION(
              '&' IN SUBSTRING(
                queryparameters,
                POSITION('utm_medium=' IN queryparameters) + 11
              )
            ) > 0 THEN POSITION(
              '&' IN SUBSTRING(
                queryparameters,
                POSITION('utm_medium=' IN queryparameters) + 11
              )
            ) - 1
            ELSE LENGTH(queryparameters) - POSITION('utm_medium=' IN queryparameters) - 10
          END
        )
        ELSE NULL
      END AS utm_medium,
      CASE
        WHEN POSITION('utm_campaign=' IN queryparameters) > 0 THEN SUBSTRING(
          queryparameters,
          POSITION('utm_campaign=' IN queryparameters) + 13,
          CASE
            WHEN POSITION(
              '&' IN SUBSTRING(
                queryparameters,
                POSITION('utm_campaign=' IN queryparameters) + 13
              )
            ) > 0 THEN POSITION(
              '&' IN SUBSTRING(
                queryparameters,
                POSITION('utm_campaign=' IN queryparameters) + 13
              )
            ) - 1
            ELSE LENGTH(queryparameters) - POSITION('utm_campaign=' IN queryparameters) - 12
          END
        )
        ELSE NULL
      END AS utm_campaign,
      CASE
        WHEN POSITION('utm_term=' IN queryparameters) > 0 THEN SUBSTRING(
          queryparameters,
          POSITION('utm_term=' IN queryparameters) + 9,
          CASE
            WHEN POSITION(
              '&' IN SUBSTRING(
                queryparameters,
                POSITION('utm_term=' IN queryparameters) + 9
              )
            ) > 0 THEN POSITION(
              '&' IN SUBSTRING(
                queryparameters,
                POSITION('utm_term=' IN queryparameters) + 9
              )
            ) - 1
            ELSE LENGTH(queryparameters) - POSITION('utm_term=' IN queryparameters) - 8
          END
        )
        ELSE NULL
      END AS utm_term,
      CASE
        WHEN POSITION('utm_content=' IN queryparameters) > 0 THEN SUBSTRING(
          queryparameters,
          POSITION('utm_content=' IN queryparameters) + 12,
          CASE
            WHEN POSITION(
              '&' IN SUBSTRING(
                queryparameters,
                POSITION('utm_content=' IN queryparameters) + 12
              )
            ) > 0 THEN POSITION(
              '&' IN SUBSTRING(
                queryparameters,
                POSITION('utm_content=' IN queryparameters) + 12
              )
            ) - 1
            ELSE LENGTH(queryparameters) - POSITION('utm_content=' IN queryparameters) - 11
          END
        )
        ELSE NULL
      END AS utm_content
    FROM
      form_completion_timing
  )

SELECT
  st.program,
  st.reachedsuccessdate::date,
  st.membershipdate::date,
  st.statusname,
  st.leadid,
  st.status_sequence,
  st.days_from_previous_status,
  st.previous_statusname,
  -- Form completion timing (IMPROVED)
  sa.form1_date::date,
  sa.form2_date::date,
  sa.hours_from_form1_to_form2,
  sa.minutes_from_form1_to_form2,
  -- Convert hours to days for reference (rounded to 1 decimal place)
  CASE
    WHEN sa.hours_from_form1_to_form2 IS NOT NULL
    THEN ROUND(CAST(sa.hours_from_form1_to_form2 AS DECIMAL) / 24.0, 1)
    ELSE NULL
  END AS days_from_form1_to_form2,
  sa.forms_completion_status,  -- NEW: Shows which forms were completed
  sa.primaryattributevalue,
  sa.primaryattributevalueid,
  sa.activitydate::date AS signup_activity_date,
  sa.referrerurl,
  sa.webpageid,
  sa.queryparameters,
  -- Parsed query parameters
  sa.lang,
  sa.utm_source,
  sa.utm_medium,
  sa.utm_campaign,
  sa.utm_term,
  sa.utm_content,
  l.sfdcaccountid
FROM
  status_transitions st
  LEFT JOIN signup_activities sa ON st.leadid = sa.leadid
  LEFT JOIN marketo.leads l on l.id = st.leadid
ORDER BY
  st.leadid,
  st.status_sequence,
  sa.activitydate DESC;