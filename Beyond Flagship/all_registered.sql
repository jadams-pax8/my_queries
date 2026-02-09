with registered as (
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
    l.company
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
    mpm.statusname not in ('Member', 'Invited')
AND 
    -- ((l.cventregistrationtype not in ('Staff', 'Vendor', 'Board Member', 'Media/Special Guest') OR (l.cventregistrationtype is null)))
    ((l.cventregistrationtype in ('Attendee', 'Attendee + Accommodations', 'VIP') AND (l.cventregistrationtype is null) OR (l.cventregistrationtype != ' ')))
),

partners as (
    select 
*
from (
select
    dp.is_current,
    dp.partner_key,
    dp.partner_id,
    dp.partner_uuid,
    dp.partner_name,
    dp.partner_segment,
    dp.partner_potential_segment,
    dp.partner_industry,
    dp.partner_billing_country,
    dp.partner_revenue_tier_description as voyager_tier,
    dp.partner_created_date,
    att.partner_attr_name,
    att.partner_attr_value
from dwh.dim_partner dp
join dwh.dim_partner_attribute att on dp.partner_uuid = att.partner_uuid
where 
    is_current = true 
    and partner_is_test = false 
    and partner_is_deleted IS FALSE
) pivot (
  max(partner_attr_value)
  for partner_attr_name in
  ('salesforce_account_id', 'salesforce_cam_user_id')
)
)

select
    r.leadid,
    r.program,
    r.statusname,
    r.sfdcaccountid,
    p.partner_id,
    p.partner_name,
    r.company,
    r.mktoname,
    r.email,
    p.partner_billing_country,
    r.cventregistrationtype
from registered r
join partners p on p.salesforce_account_id = r.sfdcaccountid
where partner_id not in ('1')
order by leadid desc