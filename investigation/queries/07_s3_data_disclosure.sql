-- S3 object-level DATA events: what the key read/exfiltrated and how much.
-- resources UNNEST gives the object ARN; bytesTransferredOut is the volume.
SELECT eventtime, eventname, sourceipaddress, r.arn AS object_arn,
       json_extract_scalar(additionaleventdata, '$.bytesTransferredOut') AS bytes_out
FROM ir_cloudtrail
CROSS JOIN UNNEST(resources) AS t(r)
WHERE useridentity.accesskeyid = '{{ACCESS_KEY_ID}}'
  AND date BETWEEN '{{DATE_START}}' AND '{{DATE_END}}'
  AND eventsource = 's3.amazonaws.com'
  AND eventname IN ('GetObject','ListObjects','ListObjectsV2','HeadObject','GetObjectAcl')
ORDER BY eventtime;
