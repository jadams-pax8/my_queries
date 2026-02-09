SELECT
    o.createddate::date,
    o.isclosed,
    o.iswon,
    o.closedate::date,
    o.id as oppty_id,
    o.accountid,
    an.name as account_name,
    -- case 
    --     when o.recordtypeid = '0122L000000eWTVQA2' then 'Vendor Opp'
    --     when o.recordtypeid = '0122L000000F42oQAC' then 'Sub Deal'
    -- end as opp_type,
    o.name,
    o.category__c,
    o.subcategory__c,
    a.name as vendor_name,
    o.vendor_opportunity__c, -- Parent Opp?
    o.stagename,
    o.vendor_lookup__c, -- Matches to Vendor Account in sf.account
    o.amount, 
    o.nmrr__c as projected_nmrr,
    o.account_billing_country__c,
    o.opportunity_category__c,
    o.full_salesforce_id_o__c,
    o.ownerid,
    o.account_owner__c
    -- ocr.contactid,
    -- ocr.role
FROM sf.opportunity o
-- left join sf.opportunitycontactrole ocr on ocr.opportunityid = o.id -- This can create duplicate Opptys if there are multiple contacts
left join sf.account a on a.id = o.vendor_lookup__c
left join sf.account an on an.id = o.accountid
WHERE
    o.recordtypeid in ('0122L000000eWTVQA2')
    -- , '0122L000000F42oQAC')
    -- How to relate to MQLs, Campaigns, Etc.?
order by createddate desc