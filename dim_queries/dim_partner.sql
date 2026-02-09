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
  -- is_current = true 
    partner_is_test = false 
    and partner_is_deleted IS FALSE
) pivot (
  max(partner_attr_value)
  for partner_attr_name in
  ('salesforce_account_id', 'salesforce_cam_user_id')
)
limit 100


--- 
-- SELECT
--     dp.partner_key,
--     dp.partner_id,
--     dp.partner_uuid,
--     dp.partner_name,
--     dp.partner_business_unit_code,
--     dp.partner_business_unit_name,
--     dp.partner_segment,
--     dp.partner_potential_segment,
--     dp.partner_industry,
--     dp.partner_billing_country,
--     dp.partner_payment_type_funding,
--     dp.partner_revenue_tier,
--     dp.partner_revenue_tier_description,
--     dp.partner_created_date,
--     dp.partner_is_deleted,
--     dp.partner_is_test,
--     dp.partner_payment_term_in_days,
--     MAX(CASE WHEN dpa.partner_attr_name = 'billing_city' THEN dpa.partner_attr_value END) AS billing_city,
--     MAX(CASE WHEN dpa.partner_attr_name = 'billing_country' THEN dpa.partner_attr_value END) AS billing_country,
--     MAX(CASE WHEN dpa.partner_attr_name = 'billing_postal_code' THEN dpa.partner_attr_value END) AS billing_postal_code,
--     MAX(CASE WHEN dpa.partner_attr_name = 'billing_state' THEN dpa.partner_attr_value END) AS billing_state,
--     MAX(CASE WHEN dpa.partner_attr_name = 'billing_street' THEN dpa.partner_attr_value END) AS billing_street,
--     MAX(CASE WHEN dpa.partner_attr_name = 'billing_street_2' THEN dpa.partner_attr_value END) AS billing_street_2,
--     MAX(CASE WHEN dpa.partner_attr_name = 'domain' THEN dpa.partner_attr_value END) AS domain,
--     MAX(CASE WHEN dpa.partner_attr_name = 'first_positive_recurring_revenue_date' THEN dpa.partner_attr_value END) AS first_positive_recurring_revenue_date,
--     MAX(CASE WHEN dpa.partner_attr_name = 'number_of_employees' THEN dpa.partner_attr_value END) AS number_of_employees,
--     MAX(CASE WHEN dpa.partner_attr_name = 'partner_activated_date' THEN dpa.partner_attr_value END) AS partner_activated_date,
--     MAX(CASE WHEN dpa.partner_attr_name = 'partner_is_activated' THEN dpa.partner_attr_value END) AS partner_is_activated,
--     MAX(CASE WHEN dpa.partner_attr_name = 'projected_account_segmentation' THEN dpa.partner_attr_value END) AS projected_account_segmentation,
--     MAX(CASE WHEN dpa.partner_attr_name = 'salesforce_account_id' THEN dpa.partner_attr_value END) AS salesforce_account_id,
--     MAX(CASE WHEN dpa.partner_attr_name = 'salesforce_cam_user_id' THEN dpa.partner_attr_value END) AS salesforce_cam_user_id,
--     MAX(CASE WHEN dpa.partner_attr_name = 'territory' THEN dpa.partner_attr_value END) AS territory
-- FROM
--     dwh.dim_partner dp
-- LEFT JOIN
--     dwh.dim_partner_attribute dpa ON dp.partner_uuid = dpa.partner_uuid
-- 	and dpa.is_latest is true
-- WHERE
--     dp.is_current = true
--     and partner_is_deleted is not true
--     and partner_is_test is not true
-- GROUP BY
--     dp.partner_key,
--     dp.partner_id,
--     dp.partner_uuid,
--     dp.partner_name,
--     dp.partner_business_unit_code,
--     dp.partner_business_unit_name,
--     dp.partner_segment,
--     dp.partner_potential_segment,
--     dp.partner_industry,
--     dp.partner_billing_country,
--     dp.partner_payment_type_funding,
--     dp.partner_revenue_tier,
--     dp.partner_revenue_tier_description,
--     dp.partner_created_date,
--     dp.partner_is_deleted,
--     dp.partner_is_test,
--     dp.partner_payment_term_in_days