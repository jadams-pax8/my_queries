SELECT
    l.createdat::date AS created_date, 
    l.id, 
    l.lifecycle_status__c,
    l.sfdctype,
    l.contact_recordtype_name__c,
    CASE
      WHEN l.sfdctype = 'Contact'
           AND l.contact_recordtype_name__c = 'Partner'
        THEN 'Partner'
      WHEN (l.sfdctype = 'Contact'
             AND l.contact_recordtype_name__c = 'Prospect')
           OR (l.sfdctype = 'Contact'
             AND l.contact_recordtype_name__c IS NULL)
             OR (l.sfdctype = 'Contact'
             AND l.contact_recordtype_name__c = 'Customer')
           OR l.sfdctype = 'Lead'
           OR l.sfdctype IS NULL
        THEN 'Prospect'
      ELSE l.contact_recordtype_name__c
    END AS sfdctype_updated, 
    l.country, 
    l.company, 
    l.email, 
    l.mktoname, 
    l.contact_role__c AS user_role, 
    l.behaviorscore, 
    l.sfdcaccountid, 
    l.sfdcleadid, 
    l.sfdccontactid,
    l.sfdcleadownerid, 
    l.leadsource, 
    l.partner_segmentation__c, 
    l.first_utm_source__c, 
    l.first_utm_campaign__c, 
    l.last_utm_source__c, 
    l.last_utm_campaign__c, 
    l.unsubscribed, 
    l.globallysuppressed,
    l.istestrecord
FROM marketo.leads l