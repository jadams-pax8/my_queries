-- sfdcaccountid,
-- primary contact 
-- CAM

with partners as (
    select 
*
from (
select
    --dp.is_current,
    --dp.partner_key,
    dp.partner_id,
    dp.partner_uuid,
    dp.partner_name,
    --dp.partner_segment,
    --dp.partner_potential_segment,
    --dp.partner_industry,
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
  ('salesforce_account_id', 
  'salesforce_cam_user_id', 
  'primary_admin_email', 
  'primary_admin_name')
))


select
p.*,
u.firstname + ' ' + u.lastname as CAM_name,
u.email as CAM_email
from partners p
join sf.user u on p.salesforce_cam_user_id = u.id
where p.partner_name in (
'Sourcepass Inc.',
'Inflection Point MSP Ltd',
'Imperium Data Services',
'Warren Averett Technology Group',
'Kaine Mathrick Tech',
'Intalex Ltd',
'Lighthouse IT',
'Clarity Technology Group',
'Computer Care (UK) Ltd',
'Paradigm Technologies',
'Centerlink Technologies',
'Expera Information Technology Inc.',
'Brown Arrow Technologies',
'CRU Technologies Ltd',
'First Focus IT Pty Ltd',
'Access Systems, Inc.',
'Fox Technologies',
'Bluestone Solutions LLC',
'NETCorp IT Solutions PTY LTD',
'Electronics Unlimited Inc',
'Kindleworth (Services) Limited',
'Big Fish Network Solutions',
'Campbell Business Solutions',
'Jax IT Consulting',
'X10 Networks',
'Groupe Solulan',
'iVenture Solutions',
'Darkhorse Tech, Inc.',
'BN Information Security Limited',
'top.media GmbH',
'CSpire',
'Lyra - Unified IT Pty Ltd ',
'CoreTech',
'My I.T. Consultants',
'Scorpio Computers Ltd',
'Computer Services Inc',
'M-piric IT Consultancy & Support Ltd',
'Xen Technologies Pty Ltd',
'4d Limited',
'Sharp Information Technologies',
'OnPoint Computer Solutions',
'RXT Connect',
'Vision Concept Technology',
'Octopus Computers',
'CompuFix LLC',
'Gatenby Services Ltd',
'Sentree Systems Corp',
'CSG Solutions',
'Syntacks Consulting',
'CNE ICT Professionals BV',
'Incub8',
'Umbrellar Technology Group',
'Professional Computer Associates, Inc.',
'Document Technologies',
'Shivelight',
'Blue Planet Networking Ltd',
'Netcentric IT Management',
'Realtime IT Solutions Ltd',
'Connect SWFL',
'Coast Range Technologies, Inc.',
'Octopi Managed Services',
'Intelligent IT Solutions, LLC.',
'MAV Computers LLC',
'Aureole Systems',
'Holzsager Technology Services, LLC',
'TechTonic IT Solutions Ltd'
)
order by partner_name asc