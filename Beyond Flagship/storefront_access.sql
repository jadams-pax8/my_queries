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
        'EV-2025-06-Beyond-NA-2208',
        --'EV-2024-06-Beyond-NA-1116', 
        --'EV-2024-10-Beyond-EMEA-1863', 
        --'EV-2025-10-Beyond-EMEA-2576',
        'EV-2026-06-Beyond-NA-3291'
        )
AND 
    mpm.statusname not in ('Member', 'Invited', 'Registered')
AND 
    -- ((l.cventregistrationtype not in ('Staff', 'Vendor', 'Board Member', 'Media/Special Guest') OR (l.cventregistrationtype is null)))
    ((l.cventregistrationtype in ('Attendee', 'Attendee + Accommodations', 'VIP') AND (l.cventregistrationtype is not null)))
order by hour_formatted desc
),

app_users as (
select
    dau.is_current,
    dau.app_user_UUID as app_guid,
    dau.app_user_id,
    dau.app_user_first_name + ' ' + app_user_last_name as name,
    dau.app_user_email,
    dau.partner_uuid,
    dp.is_current as dp_is_current,
    dp.partner_uuid,
    dp.partner_is_deleted
from dwh.dim_app_user dau
left join dwh.dim_partner dp on dp.partner_uuid = dau.partner_uuid
where dau.is_current is True and dp.is_current is True
)

select
    a.leadid,
    a.program,
    a.statusname,
    a.cventregistrationtype,
    a.sfdcaccountid,
    a.mktoname,
    a.email,
    au.app_user_email,
    a.company,
    au.app_guid,
    au.app_user_id,
    a.partner_uuid,
    au.partner_uuid
from attendees a
left join app_users au on a.email = au.app_user_email