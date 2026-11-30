-- Every region where the key was used.
SELECT awsregion, count(*) AS calls, min(eventtime) AS first_seen, max(eventtime) AS last_seen
FROM ir_cloudtrail
WHERE useridentity.accesskeyid = '{{ACCESS_KEY_ID}}'
  AND date BETWEEN '{{DATE_START}}' AND '{{DATE_END}}'
GROUP BY awsregion
ORDER BY calls DESC;
