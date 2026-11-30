-- What the attacker TRIED but could not do (shows intent + where IAM held).
SELECT eventtime, awsregion, eventsource, eventname, errorcode, errormessage, sourceipaddress
FROM ir_cloudtrail
WHERE useridentity.accesskeyid = '{{ACCESS_KEY_ID}}'
  AND date BETWEEN '{{DATE_START}}' AND '{{DATE_END}}'
  AND errorcode IS NOT NULL
  AND (errorcode LIKE '%AccessDenied%' OR errorcode LIKE '%Unauthorized%' OR errorcode LIKE '%Forbidden%')
ORDER BY eventtime;
