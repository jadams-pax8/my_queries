 with activities_raw AS (
    SELECT 
      -- Activity Core Details
      a.marketoguid,
      a.leadid,
      a.activitydate,
      a.activitytypeid,
      a.primaryattributevalue,
      a.link,
      a.description,
      a.queryparameters,
      a.attributes,
      a.oldvalue,
      a.newvalue,
      
      -- =======================================================================
      -- Activity-Type Specific Enrichments (from exploration findings)
      -- =======================================================================
      
      -- UTM Parameters: Extract from queryparameters (types 1, 2) or link (type 11)
      CASE 
        WHEN a.activitytypeid IN ('1', '2') THEN 
          COALESCE(NULLIF(REGEXP_SUBSTR(a.queryparameters, 'utm_campaign=([^&]+)', 1, 1, 'e'), ''), 'organic')
        WHEN a.activitytypeid = '11' THEN 
          COALESCE(NULLIF(REGEXP_SUBSTR(a.link, 'utm_campaign=([^&]+)', 1, 1, 'e'), ''), 'organic')
        WHEN a.activitytypeid = '104' THEN a.primaryattributevalue
        ELSE NULL
      end as campaign,
      
      CASE 
        WHEN a.activitytypeid IN ('1', '2') THEN 
          COALESCE(NULLIF(REGEXP_SUBSTR(a.queryparameters, 'utm_source=([^&]+)', 1, 1, 'e'), ''), 'organic')
        WHEN a.activitytypeid = '11' THEN 
          COALESCE(NULLIF(REGEXP_SUBSTR(a.link, 'utm_source=([^&]+)', 1, 1, 'e'), ''), 'marketo')
        ELSE NULL
      END AS utm_source,
      
      CASE 
        WHEN a.activitytypeid IN ('1', '2') THEN 
          COALESCE(NULLIF(REGEXP_SUBSTR(a.queryparameters, 'utm_medium=([^&]+)', 1, 1, 'e'), ''), 'organic')
        WHEN a.activitytypeid = '11' THEN 
          COALESCE(NULLIF(REGEXP_SUBSTR(a.link, 'utm_medium=([^&]+)', 1, 1, 'e'), ''), 'email')
        ELSE NULL
      END AS utm_medium,
      
      CASE 
        WHEN a.activitytypeid IN ('1', '2') THEN 
          REGEXP_SUBSTR(a.queryparameters, 'utm_campaign=([^&]+)', 1, 1, 'e')
        WHEN a.activitytypeid = '11' THEN 
          REGEXP_SUBSTR(a.link, 'utm_campaign=([^&]+)', 1, 1, 'e')
        ELSE NULL
      END AS utm_campaign,
      oldstatus,
      newstatus     
    FROM marketo.activities a
    JOIN marketo.leads l on a.leadid = l.id
    WHERE a.activitytypeid IN ('1', '2', '11', '104', '158', '160')
      AND (
        a.activitytypeid != '104' 
        OR newstatus in ('Attended'))
      )
  -- ==========================================================================
  -- Step 5: Calculate window-level engagement metrics per MQL event
  -- ==========================================================================
  
SELECT 
  a.activitydate::date as activity_day,
  a.leadid,
  a.activitytypeid,
  atn.name as activity_name,
  a.campaign,
  
  -- Campaign ID extraction
  CASE 
    WHEN a.activitytypeid::text IN ('1', '2', '11') THEN 
      CASE 
        WHEN LEFT(a.campaign, 4) IN ('2023', '2024', '2025') THEN '0000'
        WHEN COALESCE(REGEXP_SUBSTR(a.campaign, '^[0-9]{4}'), '') != '' 
          THEN LEFT(a.campaign, 4)
        ELSE '0000'
      END
    WHEN a.activitytypeid::text = '104' THEN 
      COALESCE(NULLIF(REGEXP_SUBSTR(a.campaign, '.*-([0-9]{4})', 1, 1, 'e'), ''), '0000')
    ELSE '0000'
  END as campaign_id,
  
  -- UTM Attribution (types 1, 2, 11)
  a.utm_source,
  a.utm_medium,
  COUNT(*) as activity_count
FROM activities_raw a
LEFT JOIN marketo.activity_types atn ON a.activitytypeid = atn.id
GROUP BY 
  a.activitydate::date,
  a.activitytypeid,
  a.leadid,
  atn.name,
  a.campaign,
  CASE 
    WHEN a.activitytypeid::text IN ('1', '2', '11') THEN 
      CASE 
        WHEN LEFT(a.campaign, 4) IN ('2023', '2024', '2025') THEN '0000'
        WHEN COALESCE(REGEXP_SUBSTR(a.campaign, '^[0-9]{4}'), '') != '' 
          THEN LEFT(a.campaign, 4)
        ELSE '0000'
      END
    WHEN a.activitytypeid::text = '104' THEN 
      COALESCE(NULLIF(REGEXP_SUBSTR(a.campaign, '.*-([0-9]{4})', 1, 1, 'e'), ''), '0000')
    ELSE '0000'
  END,
  a.utm_source,
  a.utm_medium
ORDER BY activity_day DESC, activitytypeid, activity_count DESC
limit 1000;