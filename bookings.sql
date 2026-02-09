SELECT 
    fopm.partner_key,
    -- add partner_id and sfdc_account_id
    fopm.customer_key,
    fopm.product_key,
    fopm.order_provision_month,
    SUM(fopm.order_line_item_quantity) AS order_line_item_quantity,
    SUM(fopm.pax8_gross_recurring_bookings) AS pax8_gross_recurring_bookings,
    SUM(fopm.pax8_net_recurring_bookings) AS pax8_net_recurring_bookings,
    fopm.provision_end_date,
    fopm.provision_start_date,
    cur.currency_api_code,
    prod.product_display_name AS product_name,
    COUNT(fopm.order_id) AS order_id_count,
    fopm.order_line_item_is_trial,
    fopm.order_line_item_is_cancelled,
    par.partner_name,
    dc.customer_name,
    par.partner_billing_country, 
    fopm.vendor_key,              
    ven.vendor_name               
FROM dwh.fact_order_provision_by_month fopm
LEFT JOIN dwh.dim_employee demp ON fopm.employee_key_solution_consultant = demp.employee_key
LEFT JOIN dwh.dim_partner par ON par.partner_key = fopm.partner_key
LEFT JOIN dwh.dim_product prod ON prod.product_key = fopm.product_key
LEFT JOIN dwh.dim_currency cur ON cur.currency_key = fopm.currency_key
LEFT JOIN dwh.dim_customer dc ON dc.customer_key = fopm.customer_key
LEFT JOIN dwh.dim_vendor ven ON ven.vendor_key = fopm.vendor_key 
-- Filter down by dates between for Beyond
WHERE fopm.order_provision_month >= DATEADD(MONTH, -13, CURRENT_DATE)
  AND fopm.order_line_item_is_voided IS NOT TRUE
  AND NOT par.partner_is_test
  AND NOT par.partner_is_deleted
  AND NOT prod.product_is_custom
  AND NOT prod.product_is_deleted
  AND par.partner_billing_country = 'US'
GROUP BY 
    fopm.partner_key,
    fopm.customer_key,
    fopm.product_key,
    fopm.order_provision_month,
    fopm.provision_end_date,
    fopm.provision_start_date,
    cur.currency_api_code,
    prod.product_display_name,
    fopm.order_line_item_is_trial,
    fopm.order_line_item_is_cancelled,
    par.partner_name,
    dc.customer_name,
    par.partner_billing_country,
    fopm.vendor_key,    
    ven.vendor_name