-- First and last time the key was used (for MTTD math vs the simulation log).
SELECT min(eventtime) AS first_used, max(eventtime) AS last_used, count(*) AS total_calls
FROM ir_cloudtrail
WHERE useridentity.accesskeyid = '{{ACCESS_KEY_ID}}'
  AND date BETWEEN '{{DATE_START}}' AND '{{DATE_END}}';
