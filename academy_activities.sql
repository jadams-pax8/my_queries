SELECT
    a.leadid,
    a.primaryattributevalue,
    a.attributes,
    JSON_EXTRACT_PATH_TEXT(a.attributes, 'Course ID') AS course_id
FROM marketo.activities a 
WHERE activitytypeid IN ('100017')
ORDER BY marketoguid DESC
LIMIT 100