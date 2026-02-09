--MQL Marketo.Leads
WITH SignedProspects AS (
    SELECT  
        a.activitydate AS signed_date, 
        a.leadid 
    FROM marketo.activities a  
    WHERE a.activitytypeid = '13' 
      AND a.newvalue = 'Signed' 
      AND a.attributes ILIKE '%Prospect Lifecycle%' 
),

ProspectSignedDates AS (
    SELECT  
        leadid, 
        MIN(signed_date) AS signed_date 
    FROM SignedProspects 
    GROUP BY leadid
)

SELECT DISTINCT 
    l.createdat::date AS created_date, 
    l.id, 
    l.lifecycle_status__c,
    CASE
      WHEN l.sfdctype = 'Contact'
           AND l.contact_recordtype_name__c = 'Partner'
        THEN 'Partner'
      WHEN (l.sfdctype = 'Contact'
             AND l.contact_recordtype_name__c = 'Prospect')
           OR l.sfdctype = 'Lead'
           OR l.sfdctype IS NULL
        THEN 'Prospect'
      ELSE l.sfdctype
    END AS sfdctype_updated, 
    l.country, 
    l.company, 
    l.email, 
    l.mktoname, 
    l.contact_role__c AS user_role, 
    l.behaviorscore, 
    l.sfdcaccountid, 
    l.sfdcleadid, 
    l.sfdcleadownerid, 
    de.employee_first_name || ' ' || de.employee_last_name AS lead_owner, 
    l.leadsource, 
    l.partner_segmentation__c, 
    l.first_utm_source__c, 
    l.first_utm_campaign__c, 
    l.last_utm_source__c, 
    l.last_utm_campaign__c, 
    l.unsubscribed, 
    l.globallysuppressed,
    l.istestrecord,
    psd.signed_date
FROM marketo.leads l
LEFT JOIN dwh.dim_employee de 
  ON de.employee_salesforce_id = l.sfdcleadownerid 
    AND de.is_current = TRUE
LEFT JOIN ProspectSignedDates psd 
  ON l.id = psd.leadid;