SELECT
    foatpbm.owner_assignment_to_partner_key,
    foatpbm.partner_cam_day::date,
    foatpbm.partner_uuid,
    foatpbm.account_sf_id,
    foatpbm.account_owner_id,
    ds.org_rep_type,
    ds.org_rep_full_name,
    ds.org_rep_sf_id,
    ds.org_xsc_category,
    ds.org_level,
    ds.org_manager,
    ds.org_director
FROM dwh.fact_owner_assignment_to_partner_by_month foatpbm
JOIN mart_sales.dim_salesorg ds 
    ON ds.org_rep_sf_id = foatpbm.account_owner_id
WHERE ds.is_current = true
  AND foatpbm.partner_cam_day = (
      SELECT MAX(partner_cam_day)
      FROM dwh.fact_owner_assignment_to_partner_by_month
  )
ORDER BY foatpbm.partner_cam_day DESC
LIMIT 100;


-- with partners as (
-- select 
-- *
-- from (
-- select
--     dp.partner_key,
--     dp.partner_id,
--     dp.partner_uuid,
--     dp.partner_name,
--     dp.partner_segment,
--     dp.partner_potential_segment,
--     dp.partner_industry,
--     dp.partner_billing_country,
--     dp.partner_revenue_tier_description as voyager_tier,
--     dp.partner_created_date,
--     att.partner_attr_name,
--     att.partner_attr_value
-- from dwh.dim_partner dp
-- join dwh.dim_partner_attribute att on dp.partner_key = att.partner_key
-- where is_current = true and partner_is_test = false
-- ) pivot (
--   max(partner_attr_value)
--   for partner_attr_name in
--   ('salesforce_account_id', 'salesforce_cam_user_id')
-- )),

-- emp as (
-- select
-- employee_salesforce_id,
-- employee_full_name
-- from dwh.dim_employee
--     where is_current = true
-- ),

-- cams as (
-- select
--     foatpbm.partner_uuid,
--     foatpbm.account_sf_id,
--     foatpbm.account_owner_id,
--     ds.org_rep_type,
--     ds.org_rep_full_name
-- from mart_sales.dim_salesorg ds 
-- left join dwh.fact_owner_assignment_to_partner_by_month foatpbm on ds.org_rep_sf_id = foatpbm.account_owner_id
-- where ds.is_current = true 
-- group by 1,2,3,4,5
-- )

-- select
-- *
-- from partners
-- left join cams on cams.partner_uuid = partners.partner_uuid
-- left join emp on emp.employee_salesforce_id = partners.salesforce_cam_user_id
-- group by 1
-- order by 2 desc
-- limit 1000