Select 
te.tracktypeid,
te.visitorid, -- User ID?
te.accountid, -- Account ID?
te.server, -- Domain? Filter out tests
te.tabid, -- ?
te.numevents,
te.numminutes,
te.hour,
te.properties,
tt.name as event_name
From pendo.trackevents te
join pendo.tracktypes tt on te.tracktypeid = tt.id
--Where te.tracktypeid = 'l2b1sTQsrFwOsvEEiW3R5y8Vox4'
limit 100