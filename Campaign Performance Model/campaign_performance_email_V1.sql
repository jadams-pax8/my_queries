with camp as (
    with act as (
        select
            a.campaignid,
            a.activitydate::date,
            a.marketoguid,
            a.primaryattributevalue,
            a.leadid,
            at.name as email_step,
            a.link,
            SPLIT_PART(a.primaryattributevalue, '.', 1) as split_program_name,
            SPLIT_PART(a.primaryattributevalue, '.', 2) as split_email_name,
            SPLIT_PART(a.link, '?', 1) as url,
            SPLIT_PART(a.link, '?', 2) as queryparameters,
            a.isbotactivity,
            a.botactivitypattern
        from marketo.activities a
        join marketo.activity_types at on a.activitytypeid = at.id
        where activitytypeid in ('6', '7', '8', '9', '10', '11')
        and activitydate >= dateadd(month,-12,getdate())
        )
        
        select
        a.marketoguid,
        a.primaryattributevalue,
        a.activitydate,
        a.leadid,
        a.email_step,
        a.link,
        a.url,
        REGEXP_SUBSTR(a.queryparameters, 'utm_campaign=([^&]+)', 1, 1, 'e') AS utm_campaign,
        a.split_program_name,
        a.split_email_name as email_name,
        a.isbotactivity,
        a.botactivitypattern,
        p.name as program_name,
        p.id as programid
        from act a
        join marketo.programs p on a.split_program_name = p.name
    )

select 
    marketoguid,
    activitydate,
    program_name,
    email_name,
    leadid,
    email_step,
    url,
    utm_campaign,
    programid,
    coalesce(
    case
        when "zz_parent campaign id" in ('[input Parent or Event Program ID as per UTM sheet]') then '0000'
        else "zz_parent campaign id"
    end 
    ) as prnt_campaignid,
    isbotactivity,
    botactivitypattern
from (
select
c.marketoguid,
c.activitydate,
c.leadid,
c.primaryattributevalue,
c.split_program_name as program_name,
c.email_name,
c.email_step,
c.url,
c.utm_campaign,
c.isbotactivity,
c.botactivitypattern,
c.programid,
t.name token_name, 
t.value token_value
from camp c
left join marketo.tokens t on c.programid = t.parentid
) pivot (
  max(token_value)
  for token_name in
  ('zz_Parent Campaign ID')
) 
order by activitydate desc
limit 100