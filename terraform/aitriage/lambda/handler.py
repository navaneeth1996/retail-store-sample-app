"""Entry point. Routes the two sources into the shared triage core.

- SQS records  -> Wazuh alerts (Falco / GuardDuty surfaced via Wazuh)
- EventBridge  -> CloudTrail risky console/API actions
Both are normalized into one shape, triaged, and published to SNS.
"""
import json
import os

import boto3

import triage_core

SNS_TOPIC = os.environ["SNS_TOPIC_ARN"]
MIN_WAZUH_LEVEL = int(os.environ.get("MIN_WAZUH_LEVEL", "10"))
_sns = boto3.client("sns")

# CloudTrail actions we consider high-risk (drives severity_hint for source A).
HIGH_RISK_ACTIONS = {
    "AuthorizeSecurityGroupIngress", "CreateUser", "CreateAccessKey",
    "AttachRolePolicy", "PutRolePolicy", "UpdateAssumeRolePolicy",
    "DeleteTrail", "StopLogging", "DeleteFlowLogs", "PutBucketPolicy",
    "DisableKey", "ConsoleLogin",
}


def lambda_handler(event, context):
    results = []
    if isinstance(event, dict) and "Records" in event:            # SQS -> Wazuh
        for rec in event["Records"]:
            try:
                alert = json.loads(rec["body"])
                if int((alert.get("rule") or {}).get("level", 0)) < MIN_WAZUH_LEVEL:
                    continue  # in-Lambda gate (replaces the ESM filter)
                results.append(_process(normalize_wazuh(alert)))
            except Exception as e:                                 # one bad record shouldn't sink the batch
                print("WAZUH record error:", type(e).__name__, str(e)[:300])
    elif isinstance(event, dict) and "detail" in event:           # EventBridge -> CloudTrail
        results.append(_process(normalize_cloudtrail(event["detail"])))
    else:
        print("Unrecognized event shape:", json.dumps(event, default=str)[:500])
    return {"processed": len(results)}


def _process(norm):
    verdict = triage_core.triage(norm)
    _publish(norm, verdict)
    return verdict


def normalize_wazuh(a):
    rule = a.get("rule", {}) or {}
    data = a.get("data", {}) if isinstance(a.get("data"), dict) else {}
    of = data.get("output_fields", {}) if isinstance(data.get("output_fields"), dict) else {}
    mitre = rule.get("mitre", {}) if isinstance(rule.get("mitre"), dict) else {}
    return {
        "source": "wazuh",
        "title": rule.get("description", "Wazuh alert"),
        "raw_summary": (a.get("full_log") or "")[:1500],
        "severity_hint": f"wazuh_level={rule.get('level')}",
        "mitre_ids": mitre.get("id", []),  # authoritative, from Falco/Wazuh enrichment
        "details": {
            "rule_id": rule.get("id"), "level": rule.get("level"), "groups": rule.get("groups"),
            "agent": (a.get("agent") or {}).get("name"),
            "falco_rule": data.get("rule"),
            "k8s_ns": of.get("k8s.ns.name"),
            "k8s_pod": of.get("k8s.pod.name"),
            "process": of.get("proc.cmdline"),
            "user": of.get("user.name"),
            "aws_guardduty": (data.get("aws") or {}) if "aws" in data else None,
        },
    }


def normalize_cloudtrail(d):
    ui = d.get("userIdentity", {}) or {}
    action = d.get("eventName")
    return {
        "source": "cloudtrail",
        "title": f"AWS API: {action}",
        "raw_summary": f"{action} by {ui.get('arn')} from {d.get('sourceIPAddress')}",
        "severity_hint": "high_risk_action" if action in HIGH_RISK_ACTIONS else "normal_action",
        "mitre_ids": [],  # CloudTrail carries no MITRE; model may infer (marked inferred)
        "details": {
            "eventName": action, "eventSource": d.get("eventSource"),
            "principal": ui.get("arn"), "principalType": ui.get("type"),
            "accountId": d.get("recipientAccountId"), "region": d.get("awsRegion"),
            "sourceIP": d.get("sourceIPAddress"), "userAgent": d.get("userAgent"),
            "errorCode": d.get("errorCode"),
            "requestParameters": d.get("requestParameters"),
        },
    }


def _publish(norm, verdict):
    subject = f"[{str(verdict.get('severity', '?')).upper()}] {norm['source']}: {norm['title']}"[:100]
    body = {
        "source": norm["source"],
        "title": norm["title"],
        "severity": verdict.get("severity"),
        "is_true_positive": verdict.get("is_true_positive"),
        "confidence": verdict.get("confidence"),
        "assessment": verdict.get("assessment"),
        "kill_chain_stage": verdict.get("kill_chain_stage"),
        "mitre_correlation": verdict.get("mitre_correlation"),          # model judgment
        "authoritative_mitre": verdict.get("authoritative_mitre"),       # data fact
        "recommended_actions": verdict.get("recommended_actions"),
        "event_details": norm["details"],
    }
    _sns.publish(TopicArn=SNS_TOPIC, Subject=subject,
                 Message=json.dumps(body, indent=2, default=str))
