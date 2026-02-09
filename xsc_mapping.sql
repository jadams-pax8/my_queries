SELECT
    a.id AS account_id,
    a.ownerid AS cam_id,
    cam_usr.name AS cam_name,
    autv.userid AS xsc_id,
    xsc_usr.name AS xsc_name,
    autv.roleinterritory2 AS xsc_role_name,
    autv.lastmodifieddate AS last_modified_date,
    CURRENT_DATE - 1 AS assignment_date
FROM sf.accountuserterritory2view AS autv
LEFT JOIN sf.account AS a
    ON a.id = autv.accountid
LEFT JOIN sf.user cam_usr
    ON a.ownerid = cam_usr.id
LEFT JOIN sf.user xsc_usr
    ON autv.userid = xsc_usr.id
WHERE autv.roleinterritory2 IS NOT NULL
    AND a.__deleted IS NOT TRUE
    AND autv.__deleted IS NOT TRUE
    AND autv.accountid = '0011a000004MKfFAAW'
ORDER BY autv.lastmodifieddate DESC;