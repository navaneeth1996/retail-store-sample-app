-- Every source IP + user agent that used the key (with call counts and first/last seen).
SELECT sourceipaddress, useragent, count(*) AS calls,
       min(eventtime) AS first_seen, max(eventtime) AS last_seen
FROM ir_cloudtrail
WHERE useridentity.accesskeyid = '{{ACCESS_KEY_ID}}'
  AND date BETWEEN '{{DATE_START}}' AND '{{DATE_END}}'
GROUP BY sourceipaddress, useragent
ORDER BY calls DESC;
