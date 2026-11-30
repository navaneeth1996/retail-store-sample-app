-- Persistence attempts: new IAM users / keys / roles, trust-policy or privilege changes.
SELECT eventtime, eventname, sourceipaddress, requestparameters, responseelements, errorcode
FROM ir_cloudtrail
WHERE useridentity.accesskeyid = '{{ACCESS_KEY_ID}}'
  AND date BETWEEN '{{DATE_START}}' AND '{{DATE_END}}'
  AND eventname IN (
    'CreateUser','CreateAccessKey','CreateLoginProfile','CreateRole',
    'AttachUserPolicy','AttachRolePolicy','PutUserPolicy','PutRolePolicy',
    'UpdateAssumeRolePolicy','AddUserToGroup')
ORDER BY eventtime;
