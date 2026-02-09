SELECT
    mpm.leadid,
    mpm.membershipdate::date,
    mpm.updatedat::date,
    mpm.program,
    mpm.programid,
    mpm.statusname,
    l.sfdcaccountid,
    l.mktoname,
    l.email,
    l.company,
    l.cventregistrationtype,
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
    mpm.statusname not in ('Member', 'Invited')
AND 
    -- ((l.cventregistrationtype not in ('Staff', 'Vendor', 'Board Member', 'Media/Special Guest') OR (l.cventregistrationtype is null)))
    ((l.cventregistrationtype in ('Attendee', 'Attendee + Accommodations', 'VIP') AND (l.cventregistrationtype is not null)))
order by hour_formatted desc