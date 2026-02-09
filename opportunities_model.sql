SELECT
    o.createddate::date as opp_created_date,
    o.isclosed as opp_isclosed,
    o.iswon,
    o.closedate::date as opp_close_date,
    o.id as opportunity_id,
    o.accountid as partner_sf_account_id,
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
    CASE
    WHEN o.nmrr__c IS NULL THEN 0
    ELSE o.nmrr__c
    END as final_opp_projected_nmrr,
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
WHERE
    o.recordtypeid in ('0122L000000eWTVQA2')
    -- , '0122L000000F42oQAC')
    -- How to relate to MQLs, Campaigns, Etc.?
order by opp_created_date desc
LIMIT 1000;