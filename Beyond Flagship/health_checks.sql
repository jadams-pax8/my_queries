-- Registrations
SELECT
    mpm.leadid,
    mpm.membershipdate::date,
    mpm.updatedat::date,
    mpm.program,
    mpm.programid,
    mpm.statusname,
    l.cventregistrationtype,
    l.sfdcaccountid,
    l.mktoname,
    l.email,
    l.company,
    l.cventregistrationtype,
    timestamp 'epoch' + mpm.__kafka_Ts / 1000 * interval '1 second' as hour_formatted
    -- CASE
    --     WHEN statusname = 'Attended' then mpm.updatedat::date
    -- ELSE 'N/A'
    -- END as attended_date
FROM
    marketo.program_members mpm 
JOIN 
    marketo.leads AS l ON l.id = mpm.leadid
WHERE
    mpm.program in (
        'EV-2025-06-Beyond-NA-2208',
        --'EV-2024-06-Beyond-NA-1116', 
        --'EV-2024-10-Beyond-EMEA-1863', 
        --'EV-2025-10-Beyond-EMEA-2576',
        'EV-2026-06-Beyond-NA-3291'
        )
AND 
    mpm.statusname not in ('Member', 'Invited', 'Registered')
AND 
    -- ((l.cventregistrationtype not in ('Staff', 'Vendor', 'Board Member', 'Media/Special Guest') OR (l.cventregistrationtype is null)))
    ((l.cventregistrationtype in ('Attendee', 'Attendee + Accommodations', 'VIP') AND (l.cventregistrationtype is null) OR (l.cventregistrationtype != ' ')))
order by hour_formatted desc


-----------------------------------------------------------------------------

-- Booth Scans
WITH RECURSIVE split_parts (
    marketoguid,
    activitydate,
    leadid,
    primaryattributevalue,
    newvalue,
    update,
    vendor,
    question,
    oldvalue,
    reason,
    part_index,
    part_value,
    hour_formatted
) AS (
    -- Anchor member
    SELECT
        marketoguid,
        activitydate::date,
        leadid,
        primaryattributevalue,
        newvalue,
        TRIM(REVERSE(SPLIT_PART(REVERSE(newvalue), ' ;', 1))) AS update,
        CASE
            WHEN POSITION(' - ' IN TRIM(REVERSE(SPLIT_PART(REVERSE(newvalue), ' ;', 1)))) > 0 THEN SPLIT_PART(TRIM(REVERSE(SPLIT_PART(REVERSE(newvalue), ' ;', 1))), ' - ', 1)
            WHEN POSITION('-' IN TRIM(REVERSE(SPLIT_PART(REVERSE(newvalue), ' ;', 1)))) > 0 THEN SPLIT_PART(TRIM(REVERSE(SPLIT_PART(REVERSE(newvalue), ' ;', 1))), '-', 1)
            ELSE TRIM(REVERSE(SPLIT_PART(REVERSE(newvalue), ' ;', 1)))
        END AS vendor,
        CASE
            WHEN POSITION(' - ' IN TRIM(REVERSE(SPLIT_PART(REVERSE(newvalue), ' ;', 1)))) > 0 THEN 
                COALESCE(
                NULLIF(
                    RTRIM(SPLIT_PART(TRIM(REVERSE(SPLIT_PART(REVERSE(newvalue), ' ;', 1))), ' - ', 2), ';'),
                    ''
                ), 
                'none'
                )
            WHEN POSITION('-' IN TRIM(REVERSE(SPLIT_PART(REVERSE(newvalue), ' ;', 1)))) > 0 THEN 
                COALESCE(
                NULLIF(
                    RTRIM(SPLIT_PART(TRIM(REVERSE(SPLIT_PART(REVERSE(newvalue), ' ;', 1))), '-', 2), ';'),
                    ''
                ), 
                'none'
                )
            ELSE RTRIM(TRIM(REVERSE(SPLIT_PART(REVERSE(newvalue), ' ;', 1))), ';')
        END AS question,
        oldvalue,
        reason,
        1 AS part_index,
        SPLIT_PART(question, '::', 1) AS part_value,
        timestamp 'epoch' + __kafka_Ts / 1000 * interval '1 second' as hour_formatted
    FROM marketo.activities
    WHERE 
        activitytypeid IN ('13') 
        AND primaryattributevalue IN (
            'Beyond Coming Soon Exhibitor Follow Up All', 
            'Beyond Exhibitor Name All',
            'Beyond MKTPLC Exhibitor Follow Up All',
            'Beyond Pax8 Follow Up All',
            'Beyond Pax8 Deal Hub All'
        )
        AND reason NOT IN ('Merge (leaddb)')
        --AND leadid IN ('2121209') -- For testing
        AND newvalue IS NOT NULL

    UNION ALL

    -- Recursive member
    SELECT
        s.marketoguid,
        s.activitydate,
        s.leadid,
        s.primaryattributevalue,
        s.newvalue,
        s.update,
        s.vendor,
        s.question,
        s.oldvalue,
        s.reason,
        s.part_index + 1,
        SPLIT_PART(s.question, '::', s.part_index + 1),
        s.hour_formatted
    FROM split_parts s
    WHERE SPLIT_PART(s.question, '::', s.part_index + 1) <> ''
)

SELECT
    marketoguid,
    activitydate,
    leadid,
    vendor,
    question,
    TRIM(REGEXP_REPLACE(part_value, '^;\\s*', '')) AS split_questions,
    oldvalue,
    newvalue,
    reason,
    part_index,
    primaryattributevalue,
    CASE
        WHEN question != 'none' or question notnull then 'Hot Lead'
        ELSE 'Warm Lead'
    END as lead_type,
    hour_formatted
FROM split_parts
ORDER BY marketoguid DESC, part_index
LIMIT 100;