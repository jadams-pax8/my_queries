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
        activitydate,
        leadid,
        primaryattributevalue,
        newvalue,
        TRIM(REVERSE(SPLIT_PART(REVERSE(newvalue), ' ;', 1))) AS update,

        -- Vendor: before the first hyphen
        CASE
            WHEN POSITION('-' IN TRIM(REVERSE(SPLIT_PART(REVERSE(newvalue), ' ;', 1)))) > 0 THEN
                TRIM(SPLIT_PART(TRIM(REVERSE(SPLIT_PART(REVERSE(newvalue), ' ;', 1))), '-', 1))
            ELSE
                TRIM(REVERSE(SPLIT_PART(REVERSE(newvalue), ' ;', 1)))
        END AS vendor,

        -- Question: after the first hyphen
        CASE
            WHEN POSITION('-' IN TRIM(REVERSE(SPLIT_PART(REVERSE(newvalue), ' ;', 1)))) > 0 THEN
                TRIM(SPLIT_PART(TRIM(REVERSE(SPLIT_PART(REVERSE(newvalue), ' ;', 1))), '-', 2))
            ELSE
                'none'
        END AS question,

        oldvalue,
        reason,
        1 AS part_index,
        SPLIT_PART(
            CASE
                WHEN POSITION('-' IN TRIM(REVERSE(SPLIT_PART(REVERSE(newvalue), ' ;', 1)))) > 0 THEN
                    TRIM(SPLIT_PART(TRIM(REVERSE(SPLIT_PART(REVERSE(newvalue), ' ;', 1))), '-', 2))
                ELSE
                    'none'
            END,
            '::', 1
        ) AS part_value,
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
    WHERE 
        s.question IS NOT NULL
        AND s.question <> 'none'
        AND POSITION('::' IN s.question) > 0
        AND SPLIT_PART(s.question, '::', s.part_index + 1) <> ''
)

SELECT
    marketoguid,
    activitydate,
    leadid,
    newvalue,
    vendor,
    question,
    TRIM(REGEXP_REPLACE(part_value, '^;\\s*', '')) AS split_questions,
    oldvalue,
    reason,
    part_index,
    primaryattributevalue,
    CASE
        WHEN question != 'none' AND question IS NOT NULL THEN 'Hot Lead'
        ELSE 'Warm Lead'
    END as lead_type,
    hour_formatted
FROM split_parts
ORDER BY marketoguid DESC, part_index;
limit 100