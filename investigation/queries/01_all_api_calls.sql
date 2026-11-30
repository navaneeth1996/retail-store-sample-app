-- Every API call made with the leaked key, ordered by time.
SELECT eventtime, awsregion, eventsource, eventname, sourceipaddress, errorcode
FROM ir_cloudtrail
WHERE useridentity.accesskeyid = '{{ACCESS_KEY_ID}}'
  AND date BETWEEN '{{DATE_START}}' AND '{{DATE_END}}'
ORDER BY eventtime;
