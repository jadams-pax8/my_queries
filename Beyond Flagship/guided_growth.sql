SELECT
    marketo.activities.campaignid AS campaignid,
    marketo.activities.marketoguid AS marketoguid,
    marketo.activities.primaryattributevalue AS Campaign_2,
    marketo.activities.primaryattributevalueid AS primaryattributevalueid,
    marketo.activities.actionresult AS actionresult,
    marketo.activities.activitydate AS activitydate,
    marketo.activities.attributes AS attributes,
    marketo.activities.leadid AS leadid,
    json_extract_path_text(marketo.activities.attributes, 'New Status') AS Status,
    json_extract_path_text(marketo.activities.attributes, 'Program Member ID') AS program_member_id
FROM marketo.activities 
WHERE marketo.activities.activitytypeid = 104
    AND LOWER(marketo.activities.primaryattributevalue) LIKE 'gg%' 
    AND LOWER(marketo.activities.actionresult) = 'succeeded';

----------

SELECT
marketoguid,
activitydate::date,
leadid,
primaryattributevalue,
primaryattributevalueid,
CASE
     WHEN primaryattributevalueid = 4263 THEN 'Data and AI'
     WHEN primaryattributevalueid = 4262 THEN 'Security'
END as topic
from marketo.activities
    where activitytypeid in ('24')
    AND primaryattributevalueid in (
        '4263', -- Data and AI GG
        '4262'  -- Security GG
        )
order by activitydate desc
limit 100