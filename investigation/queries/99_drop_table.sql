-- cleanup node: drop the ephemeral table (S3 logs are untouched).
DROP TABLE IF EXISTS ir_cloudtrail;
