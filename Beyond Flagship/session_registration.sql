select
    s.marketoguid,
    s.createdat::date,
    s.updatedat::date,
    s.leadid,
    s.eventname,
    s.sessionname,
    s.Sessionparticipationstatus,
    s.Sessionregistrationstatus,
    s.sessionstub,
    l.cventregistrationtype
from marketo.session_registration_and_participation s
JOIN 
    marketo.leads AS l ON l.id = s.leadid
where eventname in (
    --'Pax8 Beyond 2024', 
    'Pax8 Beyond 2025'
    --'Pax8 Beyond EMEA: Berlin 2024', 
    --'Pax8 Beyond EMEA: Amsterdam 2025'
    )
--and sessionname in ('Welcome Reception and Vendor Expo')
--and Sessionparticipationstatus is True