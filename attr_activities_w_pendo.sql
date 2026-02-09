-- Unified Campaign + Pendo Activity
-- Grain: one row per (activity_day, leadid, activitytypeid, activity_name, campaign, campaign_id, utm_source, utm_medium)
-- plus activity_count and activity_source ('Marketo' | 'Pendo').
-- Verification: run without LIMIT and compare SELECT activity_source, COUNT(*) FROM (...) AS u GROUP BY activity_source to baseline counts.
WITH latest_marketo AS (
    SELECT
        id,
        email,
        sfdccontactid,
        createdat,
        updatedat,
        ROW_NUMBER() OVER (
            PARTITION BY email
            ORDER BY updatedat DESC, createdat DESC
        ) AS rank
    FROM marketo.leads
    WHERE email IS NOT NULL
),
activities_raw AS (
    SELECT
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
        CASE
            WHEN a.activitytypeid IN ('1', '2') THEN
                COALESCE(NULLIF(REGEXP_SUBSTR(a.queryparameters, 'utm_campaign=([^&]+)', 1, 1, 'e'), ''), 'organic')
            WHEN a.activitytypeid = '11' THEN
                COALESCE(NULLIF(REGEXP_SUBSTR(a.link, 'utm_campaign=([^&]+)', 1, 1, 'e'), ''), 'organic')
            WHEN a.activitytypeid = '104' THEN a.primaryattributevalue
            ELSE NULL
        END AS campaign,
        CASE
            WHEN a.activitytypeid IN ('1', '2', '104') THEN
                COALESCE(NULLIF(REGEXP_SUBSTR(a.queryparameters, 'utm_source=([^&]+)', 1, 1, 'e'), ''), 'organic')
            WHEN a.activitytypeid = '11' THEN
                COALESCE(NULLIF(REGEXP_SUBSTR(a.link, 'utm_source=([^&]+)', 1, 1, 'e'), ''), 'marketo')
            ELSE NULL
        END AS utm_source,
        CASE
            WHEN a.activitytypeid IN ('1', '2', '104') THEN
                COALESCE(NULLIF(REGEXP_SUBSTR(a.queryparameters, 'utm_medium=([^&]+)', 1, 1, 'e'), ''), 'organic')
            WHEN a.activitytypeid = '11' THEN
                COALESCE(NULLIF(REGEXP_SUBSTR(a.link, 'utm_medium=([^&]+)', 1, 1, 'e'), ''), 'email')
            ELSE NULL
        END AS utm_medium,
        CASE
            WHEN a.activitytypeid IN ('1', '2', '104') THEN COALESCE(NULLIF(REGEXP_SUBSTR(a.queryparameters, 'utm_campaign=([^&]+)', 1, 1, 'e'), ''), 'organic')
            WHEN a.activitytypeid = '11' THEN COALESCE(NULLIF(REGEXP_SUBSTR(a.link, 'utm_campaign=([^&]+)', 1, 1, 'e'), ''), 'organic')
            ELSE NULL
        END AS utm_campaign,
        a.oldstatus,
        a.newstatus
    FROM marketo.activities a
    JOIN marketo.leads l ON a.leadid = l.id
    WHERE a.activitytypeid IN ('1', '2', '11', '104', '158', '160')
      AND (a.activitytypeid != '104' OR a.newstatus IN ('Attended'))
),
marketo_agg AS (
    SELECT
        a.activitydate::date AS activity_day,
        a.leadid::TEXT AS leadid,
        a.activitytypeid::TEXT AS activitytypeid,
        CASE
            WHEN a.activitytypeid::text = '1' AND a.primaryattributevalue LIKE 'app.pax8.com%' THEN 'Marketplace Pageview'
            WHEN a.activitytypeid::text = '1' AND a.primaryattributevalue LIKE 'www.pax8.com%' THEN 'Visit Webpage'
            ELSE atn.name
        END AS activity_name,
        a.campaign,
        CASE
            WHEN a.activitytypeid::text IN ('1', '2', '11') THEN
                CASE
                    WHEN LEFT(a.campaign, 4) IN ('2023', '2024', '2025') THEN '0000'
                    WHEN COALESCE(REGEXP_SUBSTR(a.campaign, '^[0-9]{4}'), '') != '' THEN LEFT(a.campaign, 4)
                    ELSE '0000'
                END
            WHEN a.activitytypeid::text = '104' THEN
                COALESCE(NULLIF(REGEXP_SUBSTR(a.campaign, '.*-([0-9]{4})', 1, 1, 'e'), ''), '0000')
            ELSE '0000'
        END AS campaign_id,
        a.utm_campaign,
        a.utm_source,
        a.utm_medium,
        COUNT(*)::INTEGER AS activity_count,
        'Marketo'::VARCHAR(10) AS activity_source
    FROM activities_raw a
    LEFT JOIN marketo.activity_types atn ON a.activitytypeid = atn.id
    GROUP BY
        a.activitydate::date,
        a.activitytypeid,
        a.leadid,
        CASE
            WHEN a.activitytypeid::text = '1' AND a.primaryattributevalue LIKE 'app.pax8.com%' THEN 'Marketplace Pageview'
            WHEN a.activitytypeid::text = '1' AND a.primaryattributevalue LIKE 'www.pax8.com%' THEN 'Visit Webpage'
            ELSE atn.name
        END,
        a.campaign,
        CASE
            WHEN a.activitytypeid::text IN ('1', '2', '11', '104') THEN
                CASE
                    WHEN LEFT(a.campaign, 4) IN ('2023', '2024', '2025') THEN '0000'
                    WHEN COALESCE(REGEXP_SUBSTR(a.campaign, '^[0-9]{4}'), '') != '' THEN LEFT(a.campaign, 4)
                    ELSE '0000'
                END
            WHEN a.activitytypeid::text = '104' THEN
                COALESCE(NULLIF(REGEXP_SUBSTR(a.campaign, '.*-([0-9]{4})', 1, 1, 'e'), ''), '0000')
            ELSE '0000'
        END,
        a.utm_campaign,
        a.utm_source,
        a.utm_medium
),
-- Pendo: no UTM columns in pendo.trackevents/visitors/tracktypes; using constants. Re-run investigation (schema_trackevents.sql, properties sample) to switch to real UTM if available.
pendo_events AS (
    SELECT
        (timestamp 'epoch' + (te.hour / 1000) * interval '1 second')::date AS activity_day,
        ml.id AS leadid,
        te.tracktypeid AS activitytypeid,
        tt.name AS activity_name,
        COALESCE(NULLIF(TRIM(JSON_EXTRACT_PATH_TEXT(te.properties, 'banner_id')), ''),
            COALESCE(NULLIF(TRIM(JSON_EXTRACT_PATH_TEXT(te.properties, 'banner_id')), ''), 'n/a')) AS banner_id,
        COALESCE(NULLIF(TRIM(JSON_EXTRACT_PATH_TEXT(te.properties, 'utm_campaign')), ''),
            COALESCE(NULLIF(TRIM(JSON_EXTRACT_PATH_TEXT(te.properties, '__utm__', 'campaign')), ''), 'Pendo')) AS campaign,
        CASE
            WHEN LEFT(COALESCE(NULLIF(TRIM(JSON_EXTRACT_PATH_TEXT(te.properties, 'utm_campaign')), ''),
                COALESCE(NULLIF(TRIM(JSON_EXTRACT_PATH_TEXT(te.properties, '__utm__', 'campaign')), ''), 'organic')), 4) IN ('2023', '2024', '2025') THEN '0000'
            WHEN COALESCE(REGEXP_SUBSTR(COALESCE(NULLIF(TRIM(JSON_EXTRACT_PATH_TEXT(te.properties, 'utm_campaign')), ''),
                COALESCE(NULLIF(TRIM(JSON_EXTRACT_PATH_TEXT(te.properties, '__utm__', 'campaign')), ''), 'organic')), '^[0-9]{4}'), '') != '' 
                THEN LEFT(COALESCE(NULLIF(TRIM(JSON_EXTRACT_PATH_TEXT(te.properties, 'utm_campaign')), ''),
                    COALESCE(NULLIF(TRIM(JSON_EXTRACT_PATH_TEXT(te.properties, '__utm__', 'campaign')), ''), 'organic')), 4)
            ELSE '0000'
        END AS campaign_id,
        COALESCE(NULLIF(TRIM(JSON_EXTRACT_PATH_TEXT(te.properties, 'utm_campaign')), ''),
            COALESCE(NULLIF(TRIM(JSON_EXTRACT_PATH_TEXT(te.properties, '__utm__', 'campaign')), ''), 'organic')) AS utm_campaign,
        COALESCE(NULLIF(TRIM(JSON_EXTRACT_PATH_TEXT(te.properties, 'utm_source')), ''),
            COALESCE(NULLIF(TRIM(JSON_EXTRACT_PATH_TEXT(te.properties, '__utm__', 'source')), ''), 'organic')) AS utm_source,
        COALESCE(NULLIF(TRIM(JSON_EXTRACT_PATH_TEXT(te.properties, 'utm_medium')), ''),
            COALESCE(NULLIF(TRIM(JSON_EXTRACT_PATH_TEXT(te.properties, '__utm__', 'medium')), ''), 'organic')) AS utm_medium
    FROM pendo.trackevents te
    JOIN pendo.tracktypes tt ON te.tracktypeid = tt.id
    LEFT JOIN pendo.visitors v ON v.id = te.visitorid
    LEFT JOIN dwh.dim_app_user dau ON dau.app_user_uuid = v.id
        AND (
            (te.lasttime IS NOT NULL
             AND (timestamp 'epoch' + (CASE WHEN te.lasttime >= 1000000000000 THEN te.lasttime / 1000.0 ELSE te.lasttime END) * interval '1 second')
                 BETWEEN dau.effective_date AND dau.expiration_date)
            OR (te.lasttime IS NULL AND dau.is_current IS TRUE)
        )
    LEFT JOIN latest_marketo ml ON ml.email = dau.app_user_email AND ml.rank = 1
    WHERE tt.name IN (
        'ordering-checkout',
        'public-storefront-viewed',
        'marketing-manager-banner-clicked',
        'marketing-manager-banner-cta-clicked',
        'marketing-manager-banner-impression',
        'banner-clicked',
        'banner-cta-clicked'
    )
      AND ml.email IS NOT NULL
),
pendo_agg AS (
    SELECT
        e.activity_day,
        e.leadid::TEXT AS leadid,
        e.activitytypeid::TEXT AS activitytypeid,
        e.activity_name,
        e.banner_id,
        f.name as feature_name,
        e.campaign,
        e.campaign_id,
        e.utm_campaign,
        e.utm_source,
        e.utm_medium,
        COUNT(*)::INTEGER AS activity_count,
        'Pendo'::VARCHAR(10) AS activity_source
    FROM pendo_events e
    join pendo.features f on f.id = e.banner_id
    GROUP BY
        activity_day,
        leadid,
        activitytypeid,
        activity_name,
        banner_id,
        feature_name,
        campaign,
        campaign_id,
        utm_campaign,
        utm_source,
        utm_medium
)
SELECT
    activity_day,
    leadid,
    activitytypeid,
    -- primaryattributevalue,
    CASE WHEN activity_name = 'Change Status in Progression' THEN 'Attended Event' ELSE activity_name END AS activity_name,
    -- null as feature_name,
    campaign,
    campaign_id,
    utm_campaign,
    utm_source,
    utm_medium,
    activity_count,
    activity_source
FROM marketo_agg
UNION ALL
SELECT
    activity_day,
    leadid,
    activitytypeid,
    -- null as primaryattributevalue,
    activity_name,
    -- feature_name,
    campaign,
    campaign_id,
    utm_campaign,
    utm_source,
    utm_medium,
    activity_count,
    activity_source
FROM pendo_agg
ORDER BY activity_day DESC, leadid
LIMIT 1000;