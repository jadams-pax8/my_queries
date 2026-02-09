select
pm.*,
p.name as event_name,
l.mktoname as attendee_name,
l.email as attendee_email,
l.sfdcaccountid as attendee_sfdcccount_id
from marketo.program_members pm
join marketo.programs p on pm.programid = p.id
left join marketo.leads l on pm.leadid = l.id
where programid in (
    '3651',
    '3697',
    '3698',
    '3699',
    '3700',
    '3701',
    '3702'
)