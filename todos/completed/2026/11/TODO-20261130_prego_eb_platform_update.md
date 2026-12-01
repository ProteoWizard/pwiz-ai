# Fix failing managed platform updates on the Prego Elastic Beanstalk environment

## Branch Information
- **Branch**: None (AWS configuration change only; no code)
- **Created**: 2026-11-30
- **Completed**: 2026-11-30
- **Status**: Completed
- **Environment**: `Prego-env-tomcat-9-al2023` (`e-i2cknhhgsj`), application `prego`, us-west-2
- **Type**: Single instance, Tomcat 9 / Corretto 11 on Amazon Linux 2023, managed updates Fridays 00:00 UTC

## Objective

Every weekly managed platform update since 2026-09-04 had failed and rolled back, leaving the
environment stuck on platform 5.9.0 while the targets moved from 5.14.7 to 5.15.4. Find the root
cause, fix it, and get the environment onto the current platform.

## Root Cause

The environment had `aws:ec2:vpc AssociatePublicIpAddress = false`, which was baked into the launch
template and overrode the subnet's own public IP setting (`subnet-fda7858b` has
`MapPublicIpOnLaunch = true`).

- The subnet is public: its only outbound route is `0.0.0.0/0 -> igw-44b23620`, with no NAT gateway
  and no VPC endpoints. An instance there needs a public IP to reach AWS services.
- The running instance worked only because it held the environment's Elastic IP (54.188.204.71).
- Managed updates use an immutable deployment: a temporary instance is launched in a temporary
  Auto Scaling group, and the Elastic IP only moves to it after it passes its checks. That temporary
  instance had only a private IP, so it could not reach Elastic Beanstalk, CloudFormation or S3 to
  download the platform hooks or the app, or to send its ready signal.
- Every attempt failed the same way after ~33 minutes: `AWSEBInstanceLaunchWaitCondition` failed
  in `awseb-e-i2cknhhgsj-immutable-stack`, and the instance "did not respond in the allowed command
  timeout". The action then aborted with `RollbackSuccessful`.

Ruled out: security group egress (all three groups allowed all outbound traffic), the subnet network
ACL (default allow all), and the instance profile and service role (standard Elastic Beanstalk roles).

## Security Group Review

Before the change, the instance had three security groups. Two were owned by other, still-running
Elastic Beanstalk environments:

| Group | Owner | Inbound |
|---|---|---|
| `sg-042e960bf01da12c4` | `Prego-env-tomcat-9` (`e-hapgtrjmi5`) | 80 from `0.0.0.0/0` |
| `sg-ae037cd6` | `prego-maccoss` (`e-8jqv4sdstk`) | 80 from `0.0.0.0/0` |
| `sg-0309e1f407596a8c6` | this environment | 80 and 22 from `0.0.0.0/0` |

Problems: SSH was open to the whole internet, and the borrowed groups meant other environments
could change this instance's exposure, and terminating either of them would get stuck deleting a
group still in use here.

## Tasks

- [x] Diagnose the failing managed platform updates (events, managed action history, launch template, subnet routing)
- [x] Review the security groups and network ACL applied to the instance
- [x] Set `aws:ec2:vpc AssociatePublicIpAddress = true`
- [x] Restrict SSH: `aws:autoscaling:launchconfiguration SSHSourceRestriction` limited to the lab's /23 range
- [x] Remove the borrowed groups: `aws:autoscaling:launchconfiguration SecurityGroups = sg-0309e1f407596a8c6`
- [x] Run the managed platform update to 5.15.4

All three settings were applied in one `update-environment` call using an options JSON file (the
SSH restriction value contains commas, which the inline `--option-settings` syntax cannot handle),
after checking them with `validate-configuration-settings`. The developer ran the commands.

## Results (2026-11-30, UTC)

- **17:10-17:13**: settings change applied; instance replaced (`i-08452872f0c7e8b32` -> `i-02f975702386c7f87`).
- **17:21-17:33**: managed platform update ran. The temporary instance passed health checks at 17:27;
  the update completed successfully and the new instance `i-02bf9b32a2f601eb8` took over the Elastic IP.
- Environment now on **64bit Amazon Linux 2023 v5.15.4 running Tomcat 9 Corretto 11**, health Green / Ok.
- Verified: `AssociatePublicIpAddress = true`; only `sg-0309e1f407596a8c6` attached; inbound 80 from
  `0.0.0.0/0` and 22 from the lab range only; `http://54.188.204.71/` returns HTTP 200.
