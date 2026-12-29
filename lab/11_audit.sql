-- Who changed a definition in the last 30 days?
SELECT event_time, user_identity.email, action_name,
       request_params['name'] AS page_name, request_params['lifecycle_state'] AS state
FROM system.access.audit
WHERE service_name = 'pages'
  AND action_name IN ('createPage', 'updatePage', 'deletePage')
  AND event_date >= current_date() - INTERVAL 30 DAYS
ORDER BY event_time DESC;
