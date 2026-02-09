select
vendor_key,
vendor_name,
vendor_id,
vendor_uuid
from dwh.dim_vendor
where is_current = true
order by vendor_name asc
limit 10