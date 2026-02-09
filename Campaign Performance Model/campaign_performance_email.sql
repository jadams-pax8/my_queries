WITH camp AS (
    WITH act AS (
        SELECT
            a.campaignid,
            a.activitydate::date,
            a.marketoguid,
            a.primaryattributevalue,
            a.leadid,
            at.name AS email_step,
            a.link,
            SPLIT_PART(a.primaryattributevalue, '.', 1) AS split_program_name,
            SPLIT_PART(a.primaryattributevalue, '.', 2) AS split_email_name,
            SPLIT_PART(a.link, '?', 1) AS url,
            SPLIT_PART(a.link, '?', 2) AS queryparameters,
            a.isbotactivity,
            a.botactivitypattern
        FROM marketo.activities a
        JOIN marketo.activity_types at
            ON a.activitytypeid = at.id
        WHERE activitytypeid IN ('6', '7', '8', '9', '10', '11')
          -- AND primaryattributevalue like '%Beyond%'
          AND activitydate >= DATEADD(month, -12, GETDATE())
    )
    SELECT
        a.marketoguid,
        a.primaryattributevalue,
        a.activitydate,
        a.leadid,
        a.email_step,
        a.link,
        a.url,
        REGEXP_SUBSTR(a.queryparameters, 'utm_campaign=([^&]+)', 1, 1, 'e') AS utm_campaign,
        a.split_program_name,
        a.split_email_name AS email_name,
        a.isbotactivity,
        a.botactivitypattern,
        p.name AS program_name,
        p.id AS programid
    FROM act a
    JOIN marketo.programs p
        ON a.split_program_name = p.name
)
SELECT
    c.marketoguid,
    c.activitydate,
    c.program_name,
    c.email_name,
    c.leadid,
    c.email_step,
    c.url,
    case
        when c.utm_campaign = '' then 'organic'
        else c.utm_campaign
    end as utm_campaign,
    c.programid,
    -- Use conditional aggregation to capture zz_Parent Campaign ID, including NULLs
    MAX(CASE WHEN t.name = 'zz_Parent Campaign ID' THEN t.value END) prnt_campaignid,
    case
        when prnt_campaignid in ('[input Parent or Event Program ID as per UTM sheet]') then '0000'
        when prnt_campaignid is null then programid::text
        else prnt_campaignid
    end as campaignid,
    c.isbotactivity,
    c.botactivitypattern
FROM camp c
LEFT JOIN marketo.tokens t
    ON c.programid = t.parentid
GROUP BY
    c.marketoguid,
    c.activitydate,
    c.program_name,
    c.email_name,
    c.leadid,
    c.email_step,
    c.url,
    c.utm_campaign,
    c.programid,
    c.isbotactivity,
    c.botactivitypattern
ORDER BY c.activitydate desc,prnt_campaignid,program_name,email_name
LIMIT 1000;