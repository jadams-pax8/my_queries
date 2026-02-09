select
    m.marketoguid,
    m.activitydate,
    m.leadid,
    m.primaryattributevalue,
    o.name,
    m.attributes,
    m.activitytypeid,
    -- o.vendor__c, useless
    o.vendor_lookup__c,
    --a.name as vendor,
    CASE
        when a.name = 'Amazon Web Services' then 'Amazon Web Services (AWS)'
        when a.name = 'N-Able' then 'Nable'
        when a.name like 'Pax8 Academy%' then 'Pax8 Academy'
        when a.name = 'Perimeter 81' then 'Perimeter81'
        when a.name = 'SuperOps AI' then 'Superops'
        when a.name = 'Wasabi' then 'Wasabi Technologies'
        when a.name = 'Watchguard Technologies' then 'Watchgaurd'
        else a.name
    END as vendor,
    o.createddate as opp_created_date,
    o.closedate,
    o.id as opportunity_id,
    o.isclosed,
    o.iswon,
    o.stagename,
    o.nmrr__c as estimated_nmrr,
    o.recordtypeid
from marketo.activities m
join sf.opportunity o on o.name = m.primaryattributevalue
join sf.account a on a.id = o.vendor_lookup__c
where m.activitytypeid in (
    '34' -- Add to Opportunity
    --'36' -- Updated Opportunity
    )
    AND o.recordtypeid IN (
        '0122L000000eWTVQA2', -- Vendor Opps
        '0122L000000eUS0QAM' -- Net New Opps
        )
    AND m.activitydate > '06/09/2025'
    -- activitytypeid in ('13') and primaryattributevalue in ('Lifecycle Status) = Lead getting moved into SQL status
order by marketoguid desc
limit 100