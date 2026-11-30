-- Ephemeral CloudTrail table over the ir-trail logs bucket, partition-projected
-- by region + date so per-window queries scan almost nothing. Created by the
-- `setup` node, dropped by `cleanup`. The S3 data stays; only this metadata is ephemeral.
CREATE EXTERNAL TABLE IF NOT EXISTS ir_cloudtrail (
  eventversion STRING,
  useridentity STRUCT<
    type:STRING, principalid:STRING, arn:STRING, accountid:STRING, invokedby:STRING,
    accesskeyid:STRING, username:STRING,
    sessioncontext:STRUCT<
      attributes:STRUCT<mfaauthenticated:STRING, creationdate:STRING>,
      sessionissuer:STRUCT<type:STRING, principalid:STRING, arn:STRING, accountid:STRING, username:STRING>>>,
  eventtime STRING, eventsource STRING, eventname STRING, awsregion STRING,
  sourceipaddress STRING, useragent STRING, errorcode STRING, errormessage STRING,
  requestparameters STRING, responseelements STRING, additionaleventdata STRING,
  requestid STRING, eventid STRING,
  resources ARRAY<STRUCT<arn:STRING, accountid:STRING, type:STRING>>,
  eventtype STRING, apiversion STRING, readonly STRING, recipientaccountid STRING,
  serviceeventdetails STRING, sharedeventid STRING, vpcendpointid STRING
)
PARTITIONED BY (region STRING, `date` STRING)
ROW FORMAT SERDE 'com.amazon.emr.hive.serde.CloudTrailSerde'
STORED AS INPUTFORMAT 'com.amazon.emr.cloudtrail.CloudTrailInputFormat'
OUTPUTFORMAT 'org.apache.hadoop.hive.ql.io.HiveIgnoreKeyTextOutputFormat'
LOCATION 's3://ir-cloudtrail-logs-780233962660/AWSLogs/780233962660/CloudTrail/'
TBLPROPERTIES (
  'projection.enabled'='true',
  'projection.region.type'='enumerated',
  'projection.region.values'='us-east-1,ap-southeast-2,us-west-2,eu-west-1,ap-southeast-1',
  'projection.date.type'='date',
  'projection.date.range'='2026/11/01,NOW',
  'projection.date.format'='yyyy/MM/dd',
  'storage.location.template'='s3://ir-cloudtrail-logs-780233962660/AWSLogs/780233962660/CloudTrail/${region}/${date}'
);
