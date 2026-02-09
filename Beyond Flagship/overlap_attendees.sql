with flagship as (
SELECT 
            distinct
            leads.id as leadid,
            leads.sfdcaccountid,
            mpm.statusname,
            leads.cventregistrationtype,
            mpm.program,
            leads.email,
            leads.company
        FROM
            marketo.leads
        JOIN 
            marketo.program_members mpm ON leads.id = mpm.leadid 
        WHERE
            mpm.program in (
                'EV-2025-06-Beyond-NA-2208'
                --'EV-2024-06-Beyond-NA-1116'
                )
        AND 
            mpm.statusname in ('Attended')
        AND 
            ((leads.cventregistrationtype not in ('Staff', 'Vendor', 'Board Member', 'Media/Special Guest') OR (leads.cventregistrationtype is null)))
        -- ((leads.cventregistrationtype in ('Attendee', 'Attendee + Accommodations', '
),

emea as (
SELECT 
            distinct
            leads.id as leadid,
            leads.sfdcaccountid,
            mpm.statusname,
            leads.cventregistrationtype,
            mpm.program,
            leads.email,
            leads.company
        FROM
            marketo.leads
        JOIN 
            marketo.program_members mpm ON leads.id = mpm.leadid 
        WHERE
            mpm.program in (
                'EV-2025-10-Beyond-EMEA-2576'
                --'EV-2024-06-Beyond-NA-1116'
                )
        AND 
            mpm.statusname in ('Attended')
        AND 
            ((leads.cventregistrationtype not in ('Staff', 'Vendor', 'Board Member', 'Media/Special Guest') OR (leads.cventregistrationtype is null)))
        -- ((leads.cventregistrationtype in ('Attendee', 'Attendee + Accommodations', '
)

-- Get all records that appear in both CTEs
SELECT 
    f.leadid,
    f.email,
    f.company,
    f.sfdcaccountid,
    f.statusname as flagship_status,
    f.cventregistrationtype as flagship_registration_type,
    f.program as flagship_program,
    e.statusname as emea_status,
    e.cventregistrationtype as emea_registration_type,
    e.program as emea_program
FROM flagship f
INNER JOIN emea e ON f.leadid = e.leadid
ORDER BY f.leadid
