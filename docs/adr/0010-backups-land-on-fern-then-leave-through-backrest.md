# 0010: Backups land on Fern, then leave through Backrest

## Status

Proposed. Not fully implemented; see Gaps.

## Context

Backups grew one app at a time, so it is hard to say where a given piece of data is backed up, or whether it is at all. Every copy is also in the same room, so fire, theft or a power surge could destroy all of them.

Ivy runs the most software and the most exposed services, so it is the machine most likely to be compromised. Ransomware there must not be able to destroy the backups.

## Decision

Follow 3-2-1: three copies, on at least two devices, with one offsite.

### Machine roles

| Machine | Role | Rule |
| --- | --- | --- |
| Ivy (Proxmox: cluster nodes, Vera) | Runs apps | Disposable. Holds no credentials for backup history |
| Fern (Unraid) | Home of important data; runs Backrest | Stable, never reset. Parity covers a failed disk; it is not a backup |
| Synology (`nas.internal`) | Extra local copy | Old hardware, so never the only backup of anything |
| Cloud object storage | Offsite copy | Encrypted by restic before upload |

### What is backed up

- **Keep:** anything we would miss, including app configs.
- **Replaceable:** media, downloads, metrics, logs. Not backed up.
- **Vera:** not backed up. It only hosts remote terminal sessions; work is kept by pushing it to git.

### Data flow

```
Ivy (cluster) ──> Fern ──> Backrest ─┬─> Cloud
                                     └─> Synology
```

1. Anything that does not already live on Fern lands there first.
2. Backrest is the only tool that copies data off Fern, and sends everything we keep to both destinations.

| Data | Copy 1 | Copy 2 | Copy 3 (offsite) | Extra |
| --- | --- | --- | --- | --- |
| Cluster volumes | Ivy, live | Fern | Cloud | Synology |
| Fern's own shares | Fern, live | Synology | Cloud | |

### Adding something new

| Source | What to do |
| --- | --- |
| Cluster app | Nothing. Volumes in the default storage class are backed up by Longhorn automatically |
| Fern share | Add the path to a Backrest plan |

### Getting cluster data onto Fern

Longhorn can only push, and needs write access to its target to apply retention. It gets its own share on Fern, treated as an untrusted inbox: Ivy may damage it, but the snapshots Backrest has already taken are out of Ivy's reach.

Postgres also gets a nightly `pg_dump`, pulled by Fern with a read-only role, so it can be restored without Longhorn.

### Rules

- Nothing on Ivy can change or delete backup history.
- Ivy can only write to the Fern shares its apps need, plus the Longhorn inbox.
- The cloud key cannot permanently delete data, so a compromised Fern cannot destroy the offsite copy.
- Bitwarden holds what a restore needs when Fern is gone: restic passwords, cloud login and the Vault unseal key.
- Failed and missed backups raise an alert.
- Test a restore twice a year, including one from the cloud that treats Fern as lost.
- A new kind of source or route needs a change to this ADR.

## Alternatives considered

- **Pull cluster volumes from Fern.** Avoids the inbox, but Longhorn volumes attach to one node at a time, so every app would need its own way to expose files. It also loses automatic enrolment.
- **Back up other machines straight to the Synology and cloud, skipping Fern.** One less copy to manage, but the only local backup would be on the hardware we trust least.
- **Move the Synology offsite.** No cloud bill, but old hardware would be the only offsite copy.

## Consequences

- There is one path to understand, and new cluster apps are covered by default.
- If the Synology dies, cluster data still meets 3-2-1. Fern's own shares drop to two copies until it is replaced.
- Fern can read everything and holds the repository credentials, so it stays the machine to protect most.
- Encrypted or corrupted source data still gets backed up as a new snapshot. Recovery relies on noticing before the good snapshots expire.
- Backrest must run after the Longhorn jobs finish, or it copies a half-written inbox.

## Gaps

- No cloud copy or `pg_dump` yet (#146).
- Longhorn backups do not leave Fern. Backrest also runs at 01:00, before Longhorn's 02:00 jobs.
- The cluster subnet and Vera can write to the whole `Backups` share over NFS. Longhorn needs its own share, and Vera needs no access.
- Prometheus, Loki and Alertmanager volumes are backed up. They need to opt out.
- Vera's appdata still has a Backrest plan, which can be retired.
- Backrest's UI is published through the cluster's Traefik, so a compromised cluster could capture its login.
- The final keep list waits on measured sizes. Longhorn holds about 137 GB without metrics and logs; Fern's shares, including Camera, are not measured.
- No restore has been tested (#134).
