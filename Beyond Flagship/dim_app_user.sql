select
id,
guid,
partner_id,
contact_id,
email,
created_dt,
first_name + ' ' + last_name as name,
deleted,
is_active
from cc.app_user
limit 100