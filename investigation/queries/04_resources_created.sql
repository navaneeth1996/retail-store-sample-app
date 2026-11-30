-- Every resource the key created (incl. the request params / response so the
-- remediation phase knows exactly what to revert).
SELECT eventtime, awsregion, eventname, sourceipaddress, requestparameters, responseelements
FROM ir_cloudtrail
WHERE useridentity.accesskeyid = '{{ACCESS_KEY_ID}}'
  AND date BETWEEN '{{DATE_START}}' AND '{{DATE_END}}'
  AND eventname IN (
    'RunInstances','CreateKeyPair','CreateSecurityGroup','CreateVolume',
    'CreateUser','CreateAccessKey','CreateRole','CreateBucket','CreateFunction')
ORDER BY eventtime;
