# 0008: App object storage runs in-cluster; NAS RustFS is reserved for Terraform state

## Status

Accepted

## Context

A RustFS instance already runs on the NAS (`fern.internal`) as the Terraform state backend. State must stay outside the cluster: ADR 0005's rebuild path (`terraform apply`, then `bootstrap.sh`, then ArgoCD resync) needs state available when the cluster does not exist.

Applications now need S3-compatible storage (Toolshed file uploads first; see #54 and spec #58). Considered alternatives: (a) add app buckets to the NAS RustFS, (b) run a separate RustFS in the cluster.

The NAS instance runs a pre-1.0 build (`1.0.0-alpha.98`).

## Decision

Application object storage runs in a single-node RustFS in the cluster (spec #58). The NAS RustFS is reserved for critical data that must survive loss of the cluster, currently Terraform state, and gets no app buckets.

The NAS instance is not upgraded as part of this work; that is a separate decision.

## Consequences

- Failure domains are separate: an app storage problem cannot affect Terraform state or the ADR 0005 rebuild path, and apps have no runtime dependency on the NAS.
- One more stateful service to run in the cluster: it needs its own Longhorn volume, backups, upgrades and alerts (ADR 0001) instead of leaning on the NAS.
- App data in RustFS is only as durable as the Longhorn volume and its recurring backups to NFS, and is restored with the rest of the cluster data rather than from the NAS.
- Hard to reverse once apps hold data in the in-cluster instance, since moving buckets means migrating objects and reconfiguring consumers.
- The NAS RustFS keeps running an alpha build for state until it is deliberately upgraded.
