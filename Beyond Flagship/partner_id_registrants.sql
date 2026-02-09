with attendees as (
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
    l.company,
    timestamp 'epoch' + mpm.__kafka_Ts / 1000 * interval '1 second' as hour_formatted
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
        --'EV-2025-06-Beyond-NA-2208',
        --'EV-2024-06-Beyond-NA-1116', 
        --'EV-2024-10-Beyond-EMEA-1863', 
        'EV-2025-10-Beyond-EMEA-2576'
        --'EV-2026-06-Beyond-NA-3291'
        )
AND 
    mpm.statusname in (
    --'Member', 
    --'Invited', 
    'Registered'
    )
AND 
    -- ((l.cventregistrationtype not in ('Staff', 'Vendor', 'Board Member', 'Media/Special Guest') OR (l.cventregistrationtype is null)))
    ((l.cventregistrationtype in ('Attendee', 'APAC Attendee + Hotel', 'VIP') AND (l.cventregistrationtype is not null)))
order by hour_formatted desc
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
    a.leadid,
    a.program,
    a.statusname,
    a.cventregistrationtype,
    a.sfdcaccountid,
    a.mktoname,
    a.email,
    a.company,
    p.salesforce_account_id,
    p.partner_uuid,
    p.partner_id
from attendees a
left join partners p on a.sfdcaccountid = p.salesforce_account_id
order by mktoname asc
limit 100