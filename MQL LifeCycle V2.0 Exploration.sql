-- Pivoted Version
SELECT
  leadid,
  MAX(CASE WHEN primaryattributevalue = 'MQL Type' THEN newvalue END) AS type,
  MAX(CASE WHEN primaryattributevalue = 'MQL Type Details' THEN newvalue END) AS details
from marketo.activities a
where a.activitytypeid in ('13')
  and a.primaryattributevalue in ('MQL Type','MQL Type Details')
  and a.activitydate >= '2025-08-04'
GROUP BY leadid;



--MQL LifeCycle V2 Exploration
select 
  a.activitydate,
  a.leadid,
  a.primaryattributevalue,
  a.reason,
  a.oldvalue,
  a.newvalue,
  a.attributes 
from marketo.activities a
join marketo.leads l on l.id = a.leadid 
where a.activitytypeid in ('13','22')
  and a.primaryattributevalue in ('MQL Type','MQL Type Details')
  and a.activitydate >= '2025-08-04'
  AND (l.istestrecord IS NULL OR l.istestrecord IS NOT TRUE)
order by a.activitydate desc,leadid
limit 100



--MQL Types Specific and MQL Type Details Exploration
WITH mql_type AS (
  SELECT DISTINCT a.leadid
  FROM marketo.activities a
  JOIN marketo.leads l ON l.id = a.leadid
  WHERE a.activitytypeid IN ('13','22')
    AND a.primaryattributevalue IN ('MQL Type','MQL Type Details')
    AND a.activitydate >= DATE '2025-08-04'
    AND (l.istestrecord IS NULL OR l.istestrecord IS NOT TRUE)
    AND a.newvalue = 'Accumulated Activity' -- Chose what MQL Type you want to look at
)
SELECT
  a.activitydate,
  a.leadid,
  l.full_name__c,
  l.firstname,
  l.lastname,
  a.primaryattributevalue,
  a.reason,
  a.oldvalue,
  a.newvalue,
  a.attributes
FROM marketo.activities a
JOIN marketo.leads l
  ON l.id = a.leadid
JOIN mql_type al
  ON al.leadid = a.leadid
WHERE a.activitytypeid IN ('13','22')
  AND a.primaryattributevalue IN ('MQL Type','MQL Type Details')
  AND a.activitydate >= DATE '2025-08-04'
  AND (l.istestrecord IS NULL OR l.istestrecord IS NOT TRUE)
ORDER BY a.activitydate DESC, a.leadid;


--MQL Types Data Discovery Notes
--Channel Event
	--IF Channel Event then MQL Type Details = Attended Event Name. A
	--IF someone MQL's because of Channel Event we have no idea whether or not it was an event attendance or event registration 
--Program Enrollment
	--IF Program Enrollment then MQL Type Details = Campaign Columns
	--MQL Type is Program Name
--Accumulated Activity
	--IF Accumulated Activity then MQL Type Details = New Column called Last accumulated activity
	--MQL Type Details is EITHER Website OR LeadID Name?
--Contact Request
	--IF Contact Request then MQL Type Details = Campaign Columns IF NOT 
	--Either Form name OR UTM Parameter


--Marketo Campaign Join Info (Tie in later)
select * from mart_marketing.dim_campaign dc 
where dc.campaign_source_system = 'Marketo'
and dc.is_current is true
and dc.campaign_id = '2543'
limit 5


--Distinct MQL Types
select distinct a.newvalue as MQL_Types from marketo.activities a
join marketo.leads l on l.id = a.leadid 
where a.activitytypeid in ('13','22')
and a.primaryattributevalue in ('MQL Type')
and a.activitydate >= '2025-08-04'
AND (l.istestrecord IS NULL OR l.istestrecord IS NOT TRUE)
order by a.newvalue 
limit 100